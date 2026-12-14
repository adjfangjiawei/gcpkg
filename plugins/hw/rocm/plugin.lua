-- AMD ROCm / HIP GPU Hardware ABI Axis Plugin (Boundaries #63, #64, #66, #76).
-- Pure Lua KFD topology (`/sys/class/kfd/kfd/topology/nodes/*/properties`) + `/opt/rocm/.info/version`
-- probing and ELF SONAME auditing for `libamdhip64.so` / `libhsa-runtime` (ZERO `rocminfo` subprocess!).
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")
local version = require("gcpkg.version")

-- KFD `gfx_target_version` encodes major*10000 + minor*100 + stepping (e.g. 110000 -> "gfx1100", 90010 -> "gfx90a").
local function decode_kfd_gfx(num)
    local n = tonumber(num)
    if not n or n <= 0 then return nil end
    local maj = math.floor(n / 10000)
    local min = math.floor((n % 10000) / 100)
    local step = n % 100
    return string.format("gfx%d%x%x", maj, min, step)
end

local function matches_any(name, pats)
    for _, pat in ipairs(pats or {}) do
        if tostring(name or ""):match(pat) then return true end
    end
    return false
end

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local binfmt = scope:select_service("binfmt")
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}

        local function probe_host_rocm(opts)
            opts = opts or {}
            local gfxTargets = {}
            local kfdDir = facts.kfd_nodes_dir
            if kfdDir and fs.isdir(kfdDir) then
                for _, node in ipairs(fs.listdir(kfdDir) or {}) do
                    local propPath = util.join(kfdDir, node, "properties")
                    if fs.isfile(propPath) then
                        local raw = fs.read(propPath) or ""
                        local v = raw:match("gfx_target_version%s+(%d+)")
                        local gfx = decode_kfd_gfx(v)
                        if gfx then gfxTargets[#gfxTargets + 1] = gfx end
                    end
                end
            end
            local rocmVer = opts.rocm_version
            if not rocmVer then
                for _, vf in ipairs(facts.rocm_version_files or {}) do
                    if fs.isfile(vf) then
                        local raw = util.trim(fs.read(vf) or "")
                        rocmVer = raw:match("(%d+%.%d+[%.%d]*)")
                        if rocmVer then break end
                    end
                end
            end
            local hasHsa = false
            for _, p in ipairs(facts.hsa_lib_paths or {}) do
                if fs.isfile(p) then hasHsa = true; break end
            end
            local uniqGfx = util.uniq(gfxTargets)
            table.sort(uniqGfx)
            return {
                has_kfd = (#uniqGfx > 0) or hasHsa,
                gfx_targets = uniqGfx,
                rocm_version = rocmVer,
                gpu_arch = opts.gpu_arch or uniqGfx[1],
            }
        end

        local function inspect_artifact(_, prefix)
            local usesRocm = false
            local needed = {}
            if binfmt and binfmt.scan_prefix then
                for _, b in ipairs(binfmt.scan_prefix(prefix) or {}) do
                    for _, n in ipairs(b.needed or {}) do
                        if matches_any(n, facts.soname_patterns) then
                            usesRocm = true
                            needed[#needed + 1] = n
                        end
                    end
                end
            end
            return {
                uses_rocm = usesRocm,
                needed = util.uniq(needed),
            }
        end

        local axis = {
            name = "hw_rocm",
            priority = 61,
            probe_host = function(_, opts) return probe_host_rocm(opts) end,
            inspect_artifact = inspect_artifact,
            slot_key_part = function(f)
                if f and f.gpu_arch and f.gpu_arch ~= "" then
                    return "rocm-" .. tostring(f.gpu_arch)
                end
                return "rocm"
            end,
            compare_host = function(art, host)
                local diags = {}
                if not art or (not art.uses_rocm and not art.gpu_arch) then return diags end
                if art.uses_rocm and not host.has_kfd then
                    diags[#diags + 1] = {
                        code = "E_ROCM_KFD_MISSING",
                        message = "artifact links ROCm/HIP (" .. table.concat(art.needed or {}, ", ")
                                  .. ") but target host has no /sys/class/kfd GPU or libhsa-runtime64",
                    }
                end
                if art.gpu_arch and #(host.gfx_targets or {}) > 0 then
                    local ok = false
                    for _, g in ipairs(host.gfx_targets) do
                        if g == art.gpu_arch then ok = true; break end
                    end
                    if not ok then
                        diags[#diags + 1] = {
                            code = "E_ROCM_GFX_MISMATCH",
                            message = "artifact targets " .. tostring(art.gpu_arch)
                                      .. " which is absent from host KFD GPUs (" .. table.concat(host.gfx_targets, ", ") .. ")",
                        }
                    end
                end
                if art.min_rocm_version and host.rocm_version
                   and version.compare(art.min_rocm_version, host.rocm_version) > 0 then
                    diags[#diags + 1] = {
                        code = "E_ROCM_VERSION_TOO_NEW",
                        message = "artifact requires ROCm >= " .. tostring(art.min_rocm_version)
                                  .. " (host has " .. tostring(host.rocm_version) .. ")",
                    }
                end
                return diags
            end,
        }

        local api = { facts = facts, probe = probe_host_rocm, decode_kfd_gfx = decode_kfd_gfx }
        return {
            api = api,
            abi_axes = { axis },
            services = { hw = { rocm = { name = "rocm", impl = api, priority = 10 } } },
        }
    end,
}

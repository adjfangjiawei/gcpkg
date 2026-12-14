-- AMD ROCm / HIP Hardware ABI Axis Plugin (Boundaries #24, #63, #64, #66, #76, #87).
-- Port-First: ROCm/HIP SDK & runtime come from Store ports (`ports/rocm--amd`,
-- `ports/rocm--amd/hip-runtime`), NEVER from scanning host `/opt/rocm` or `/usr/lib`!
-- Host probing is strictly limited to read-only kernel KFD topology (`/sys/class/kfd/kfd/topology/nodes`).
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local function matches_any(name, pats)
    local low = tostring(name or ""):lower()
    for _, pat in ipairs(pats or {}) do
        if tostring(name):match(pat) or low:match(pat) then return true end
    end
    return false
end

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local elf = scope:use("plugins/binfmt/elf")
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}

        local function probe_kfd_gpus()
            local nodesDir = facts.kfd_nodes_dir or "/sys/class/kfd/kfd/topology/nodes"
            local gfxTargets = {}
            if not fs.isdir(nodesDir) then return gfxTargets end
            for _, node in ipairs(fs.listdir(nodesDir) or {}) do
                local propPath = util.join(nodesDir, node, "properties")
                if fs.isfile(propPath) then
                    local txt = fs.read(propPath) or ""
                    local gfxv = tonumber(txt:match("gfx_target_version%s+(%d+)")) or 0
                    if gfxv > 0 then
                        local maj = math.floor(gfxv / 10000)
                        local min = math.floor((gfxv % 10000) / 100)
                        local step = gfxv % 100
                        gfxTargets[#gfxTargets + 1] = string.format("gfx%d%x%x", maj, min, step)
                    end
                end
            end
            return util.uniq(gfxTargets)
        end

        local function probe_host_rocm(opts)
            opts = opts or {}
            local gfxTargets = (opts.gfx_targets and #opts.gfx_targets > 0) and opts.gfx_targets or probe_kfd_gpus()
            local tkDep = scope:dep("ports/rocm--amd")
            local hipDep = scope:dep("ports/rocm--amd/hip-runtime")
            local drvDep = scope:dep("sys-ports/amdgpu-driver")
            local rocmVer = (tkDep and (tkDep.actual_version or tkDep.version))
                or (hipDep and (hipDep.actual_version or hipDep.version))
                or nil
            return {
                has_rocm = (#gfxTargets > 0) or (drvDep ~= nil and drvDep.driver_detected == true),
                rocm_version = rocmVer,
                has_toolkit = (tkDep ~= nil),
                has_hip_runtime = (hipDep ~= nil),
                gfx_targets = gfxTargets,
            }
        end

        local function inspect_artifact(_, prefix)
            local usesRocm = false
            local needed = {}
            for _, b in ipairs(elf.scan_prefix(prefix)) do
                for _, n in ipairs(b.needed or {}) do
                    if matches_any(n, facts.soname_patterns) then
                        usesRocm = true
                        needed[#needed + 1] = n
                    end
                end
            end
            return { uses_rocm = usesRocm, needed = util.uniq(needed) }
        end

        local axis = {
            name = "hw_rocm",
            priority = 61,
            probe_host = function(_, opts) return probe_host_rocm(opts) end,
            inspect_artifact = inspect_artifact,
            slot_key_part = function(f)
                if f and f.gfx_targets and #f.gfx_targets > 0 then
                    return "rocm-" .. table.concat(f.gfx_targets, "_")
                end
                return "rocm"
            end,
            compare_host = function(art, host)
                local diags = {}
                if art and art.uses_rocm and (not host or not host.has_rocm) then
                    diags[#diags + 1] = {
                        code = "E_GPU_DRIVER_MISSING",
                        message = "artifact links ROCm/HIP (" .. table.concat(art.needed or {}, ", ")
                                  .. ") but target host has no /sys/class/kfd AMDGPU driver (@gpu-driver-rocm binding)",
                    }
                end
                return diags
            end,
        }

        local api = {
            facts = facts,
            probe = probe_host_rocm,
            probe_host = probe_host_rocm,
            toolkit_dep = function() return scope:dep("ports/rocm--amd") end,
            hip_runtime_dep = function() return scope:dep("ports/rocm--amd/hip-runtime") end,
        }
        return {
            api = api,
            abi_axes = { axis },
            services = { hw = { rocm = { name = "rocm", impl = api, priority = 10 } } },
        }
    end,
}

-- NVIDIA CUDA Hardware ABI Axis Plugin (Boundaries #10, #24, #52, #55, #63, #64, #66, #76).
-- Owns Ring-3 NVIDIA driver/CUDA semantics exclusively (ZERO Ring-3 code in microkernel!).
-- Pure Lua probing: reads `/proc/driver/nvidia/version` + `libcuda.so.1` existence on disk
-- (ZERO bare `nvidia-smi` calls, works cleanly on CPU-only cross-build hosts!).
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")
local version = require("gcpkg.version")

local function matches_any(name, pats)
    local low = tostring(name or ""):lower()
    for _, pat in ipairs(pats or {}) do
        if tostring(name):match(pat) or low:match(pat) then return true end
    end
    return false
end

local function parse_sm_num(tag)
    local n = tostring(tag or ""):match("sm_(%d+)") or tostring(tag or ""):match("compute_(%d+)")
    return tonumber(n)
end

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local binfmt = scope:select_service("binfmt")
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}

        local function probe_host_cuda(opts)
            opts = opts or {}
            local libcSvc = scope:select_service("libc")
            local driverVer = opts.nvidia_driver_version
            if not driverVer and facts.driver_version_proc and fs.isfile(facts.driver_version_proc) then
                local raw = fs.read(facts.driver_version_proc) or ""
                driverVer = raw:match("NVRM version:.-(%d+%.%d+[%.%d]*)")
                         or raw:match("Kernel Module%s+(%d+%.%d+[%.%d]*)")
            end
            local libcudaPath = nil
            for _, p in ipairs(facts.driver_lib_paths or {}) do
                if fs.isfile(p) then libcudaPath = p; break end
            end
            return {
                has_driver = (driverVer ~= nil) or (libcudaPath ~= nil),
                driver_version = driverVer,
                libcuda_path = libcudaPath,
                gpu_arch = opts.gpu_arch,
                libc = opts.libc or (libcSvc and libcSvc.facts and libcSvc.facts.runtime) or nil,
            }
        end

        local function inspect_artifact(_, prefix)
            local linksDriver, linksRuntime = false, false
            local cudartMajor = nil
            local neededCuda = {}
            if binfmt and binfmt.scan_prefix then
                for _, b in ipairs(binfmt.scan_prefix(prefix) or {}) do
                    for _, n in ipairs(b.needed or {}) do
                        if matches_any(n, facts.soname_patterns and facts.soname_patterns.driver) then
                            linksDriver = true
                            neededCuda[#neededCuda + 1] = n
                        elseif matches_any(n, facts.soname_patterns and facts.soname_patterns.runtime) then
                            linksRuntime = true
                            neededCuda[#neededCuda + 1] = n
                            local maj = n:match("libcudart%.so%.(%d+)") or n:match("cudart64_(%d+)")
                            if maj then cudartMajor = cudartMajor or maj end
                        end
                    end
                end
            end
            return {
                links_driver = linksDriver,
                links_runtime = linksRuntime,
                cudart_major = cudartMajor,
                min_cuda_version = cudartMajor and (cudartMajor .. ".0") or nil,
                needed = util.uniq(neededCuda),
            }
        end

        local axis = {
            name = "hw_cuda",
            priority = 60,
            probe_host = function(_, opts) return probe_host_cuda(opts) end,
            inspect_artifact = inspect_artifact,
            slot_key_part = function(f)
                if f and f.gpu_arch and f.gpu_arch ~= "" then
                    return "cuda-" .. tostring(f.gpu_arch)
                end
                return "cuda"
            end,
            compare_host = function(art, host)
                local diags = {}
                if not art or (not art.links_driver and not art.links_runtime and not art.gpu_arch) then
                    return diags
                end
                if host.libc == "musl" and (art.links_driver or art.links_runtime) then
                    diags[#diags + 1] = {
                        code = "E_RING3_LIBC_INCOMPATIBLE",
                        message = "NVIDIA Ring-3 CUDA driver binaries require glibc and cannot run under musl",
                    }
                end
                local binding = art.driver_binding or "direct"
                if (art.links_driver or art.links_runtime) and binding ~= "dlopen-stub" and not host.has_driver then
                    diags[#diags + 1] = {
                        code = "E_CUDA_DRIVER_MISSING",
                        message = "artifact links NVIDIA CUDA (" .. table.concat(art.needed or {}, ", ")
                                  .. ") but target host has no NVIDIA driver (/proc/driver/nvidia or libcuda.so.1)",
                    }
                end
                if art.min_cuda_version and host.driver_version then
                    local minDrv = (facts.min_driver_for_cuda or {})[tostring(art.min_cuda_version)]
                    if minDrv and version.compare(host.driver_version, minDrv) < 0 then
                        diags[#diags + 1] = {
                            code = "E_CUDA_DRIVER_TOO_OLD",
                            message = "CUDA " .. tostring(art.min_cuda_version) .. " requires NVIDIA driver >= "
                                      .. minDrv .. " (target host has " .. tostring(host.driver_version) .. ")",
                        }
                    end
                end
                local reqSm = parse_sm_num(art.gpu_arch)
                local hostSm = parse_sm_num(host.gpu_arch)
                if reqSm and hostSm and reqSm > hostSm then
                    diags[#diags + 1] = {
                        code = "E_CUDA_ARCH_INCOMPATIBLE",
                        message = "artifact compiled for " .. tostring(art.gpu_arch)
                                  .. " > target GPU " .. tostring(host.gpu_arch),
                        }
                end
                return diags
            end,
        }

        local api = {
            facts = facts,
            probe = probe_host_cuda,
            min_driver_for = function(cudaVer)
                return (facts.min_driver_for_cuda or {})[tostring(cudaVer or "")]
            end,
        }
        return {
            api = api,
            abi_axes = { axis },
            services = { hw = { cuda = { name = "cuda", impl = api, priority = 10 } } },
        }
    end,
}

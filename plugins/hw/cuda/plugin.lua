-- NVIDIA CUDA Hardware ABI Axis Plugin (Boundaries #24, #63, #64, #66, #76, #87).
-- Port-First: CUDA Toolkit (`nvcc`/headers) & `libcudart` come from Store ports
-- (`ports/cuda-toolkit--nvidia`, `ports/cuda-toolkit--nvidia/cudart`), NEVER from
-- scanning host `/usr/lib` or `/usr/local/cuda`!
-- Host probing is strictly limited to the irreplaceable kernel driver boundary
-- (`/proc/driver/nvidia/version`, while `libcuda.so.1` belongs to `sys-ports/nvidia-driver`).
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

return {
    init = function(scope, manifest)
        local fs = scope:fs()
        local binfmt = scope:select_service("binfmt")
        local facts = yaml.parse(fs.read(util.join(manifest.prefix, "share", "gcpkg", "facts.yaml")) or "") or {}

        local function read_nvidia_driver_version()
            local procPath = facts.driver_version_proc or "/proc/driver/nvidia/version"
            if fs.isfile(procPath) then
                local txt = fs.read(procPath) or ""
                local ver = txt:match("Kernel Module%s+(%d+%.%d+[%.%d]*)")
                         or txt:match("(%d+%.%d+%.%d+)")
                if ver then return ver end
            end
            return nil
        end

        local function probe_host_cuda(opts)
            opts = opts or {}
            local drvVer = opts.driver_version or read_nvidia_driver_version()
            local tkDep = scope:dep("ports/cuda-toolkit--nvidia")
            local rtDep = scope:dep("ports/cuda-toolkit--nvidia/cudart")
            local drvDep = scope:dep("sys-ports/nvidia-driver")
            local hasDriver = (drvVer ~= nil) or (drvDep ~= nil and drvDep.driver_detected == true)
            local toolkitVer = (tkDep and (tkDep.actual_version or tkDep.version))
                or (rtDep and (rtDep.actual_version or rtDep.version))
                or nil
            return {
                has_driver = hasDriver,
                driver_version = drvVer or (drvDep and drvDep.actual_version) or nil,
                has_toolkit = (tkDep ~= nil),
                has_cudart = (rtDep ~= nil),
                toolkit_version = toolkitVer,
                sm_archs = opts.sm_archs or {},
            }
        end

        local function inspect_artifact(_, prefix)
            local usesCuda = false
            local needed = {}
            local cudaMajorMinor = nil
            if binfmt and binfmt.scan_prefix then
                for _, b in ipairs(binfmt.scan_prefix(prefix) or {}) do
                    for _, n in ipairs(b.needed or {}) do
                        if matches_any(n, facts.soname_patterns) then
                            usesCuda = true
                            needed[#needed + 1] = n
                            local maj = n:match("^libcudart%.so%.(%d+%.%d+)") or n:match("^cudart64_(%d+)")
                            if maj then
                                if #maj == 3 and not maj:find(".", 1, true) then
                                    maj = maj:sub(1, 2) .. "." .. maj:sub(3, 3)
                                end
                                cudaMajorMinor = maj
                            end
                        end
                    end
                end
            end
            return {
                uses_cuda = usesCuda,
                needed = util.uniq(needed),
                cuda_version = cudaMajorMinor,
            }
        end

        local axis = {
            name = "hw_cuda",
            priority = 60,
            probe_host = function(_, opts) return probe_host_cuda(opts) end,
            inspect_artifact = inspect_artifact,
            slot_key_part = function(f)
                if f and f.sm_archs and #f.sm_archs > 0 then
                    return "cuda-" .. table.concat(f.sm_archs, "_")
                end
                if f and f.cuda_version then
                    return "cuda" .. tostring(f.cuda_version)
                end
                return "cuda"
            end,
            compare_host = function(art, host, manifestObj)
                local diags = {}
                if not art or not art.uses_cuda then return diags end
                if not host or not host.has_driver then
                    diags[#diags + 1] = {
                        code = "E_GPU_DRIVER_MISSING",
                        message = "artifact links CUDA (" .. table.concat(art.needed or {}, ", ")
                                  .. ") but target host has no NVIDIA kernel driver (/proc/driver/nvidia/version or @gpu-driver binding)",
                    }
                    return diags
                end
                local reqCuda = art.cuda_version or (manifestObj and manifestObj.cuda_version)
                local minDrv = reqCuda and (facts.min_driver_by_cuda or {})[tostring(reqCuda)]
                if minDrv and host.driver_version and version.compare(minDrv, host.driver_version) > 0 then
                    diags[#diags + 1] = {
                        code = "E_CUDA_DRIVER_TOO_OLD",
                        message = "artifact requires CUDA " .. tostring(reqCuda) .. " (min NVIDIA driver " .. minDrv
                                  .. ") > host driver " .. tostring(host.driver_version),
                    }
                end
                return diags
            end,
        }

        local api = {
            facts = facts,
            probe = probe_host_cuda,
            probe_host = probe_host_cuda,
            toolkit_dep = function() return scope:dep("ports/cuda-toolkit--nvidia") end,
            cudart_dep = function() return scope:dep("ports/cuda-toolkit--nvidia/cudart") end,
        }
        return {
            api = api,
            abi_axes = { axis },
            services = { hw = { cuda = { name = "cuda", impl = api, priority = 10 } } },
        }
    end,
}

-- Host NVIDIA GPU Driver Runtime Boundary (`sys-ports/nvidia-driver`) (Boundaries #10, #24).
-- Projects ONLY the driver runtime shared libraries listed in `facts.yaml` and optional
-- `nvidia-smi` thin wrapper into `<ctx.prefix>/{lib,bin}` — NEVER leaks unmanaged host `/usr/lib`
-- or mixes with `nvcc` (`ports/cuda-toolkit--nvidia`)!
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        if ctx.features and ctx.features.install == true then
            error("E_HOST_MUTATION_FORBIDDEN: sys-ports/nvidia-driver[install] cannot silently install kernel drivers; install the vendor driver on the host OS and use default [probe]")
        end
        local fs = ctx.fs
        local ext = ctx.use("plugins/channels/external")
        local cudaHw = ctx.use("plugins/hw/cuda")
        local facts = yaml.parse(fs.read(util.join(ctx.port_dir, "facts.yaml")) or "") or {}

        local libDir = util.join(ctx.prefix, "lib")
        local binDir = util.join(ctx.prefix, "bin")
        fs.mkdirs(libDir)

        local foundLibs = {}
        local liveness = {}
        for _, d in ipairs(facts.driver_search_dirs or {}) do
            if fs.isdir(d) then
                for _, name in ipairs(facts.driver_libs or {}) do
                    local p = util.join(d, name)
                    local dst = util.join(libDir, name)
                    if fs.isfile(p) and not fs.exists(dst) then
                        local real = fs.realpath(p) or p
                        fs.symlink(real, dst, { allow_external_target = true })
                        foundLibs[#foundLibs + 1] = name
                        liveness[#liveness + 1] = real
                    end
                end
            end
        end

        local binMap = {}
        local smi = ext.find_binary("nvidia-smi", facts.smi_search_dirs or {})
        if smi then
            ext.write_thin_wrapper(binDir, "nvidia-smi", smi)
            binMap["nvidia-smi"] = smi
            liveness[#liveness + 1] = smi
        end

        local hwFacts = (cudaHw.probe and cudaHw.probe()) or (cudaHw.probe_host and cudaHw.probe_host()) or {}
        return {
            scope = "system",
            portable = false,
            runtime_contract = "host_provided",
            actual_version = hwFacts.driver_version or "detected",
            driver_detected = (#foundLibs > 0 or hwFacts.driver_version ~= nil),
            libdirs = (#foundLibs > 0) and { libDir } or {},
            binaries = (next(binMap) ~= nil) and { binDir } or {},
            bin_map = binMap,
            libs = { "cuda" },
            liveness_paths = util.uniq(liveness),
        }
    end,
}

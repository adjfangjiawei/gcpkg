-- Lightweight CUDA Runtime Sub-Port (`ports/cuda-toolkit--nvidia/cudart`) (Boundary #55).
-- Copies ONLY `libcudart.so*` (or `cudart64_*.dll`) into `<ctx.prefix>/lib` so remote GPU
-- deployment stores remain portable & lightweight (ZERO 4GB `nvcc` / compiler toolchain!).
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")
return {
    build = function(ctx)
        local fs = ctx.fs
        local ext = ctx.use("plugins/channels/external")
        local facts = yaml.parse(fs.read(util.join(ctx.port_dir, "facts.yaml")) or "") or {}
        local probed = ext.bind_external(ctx, util.merge(ctx.mode_def and ctx.mode_def.probe or {}, {
            binaries = {},
            optional_binaries = true,
        }))
        local root = probed.sdk_root
        local libDir = util.join(ctx.prefix, "lib")
        fs.mkdirs(libDir)
        local copied = {}
        local searchDirs = {}
        if root then
            searchDirs[#searchDirs + 1] = util.join(root, "lib64")
            searchDirs[#searchDirs + 1] = util.join(root, "lib")
            searchDirs[#searchDirs + 1] = util.join(root, "bin")
        end
        for _, d in ipairs(facts.fallback_libdirs or {}) do
            searchDirs[#searchDirs + 1] = d
        end
        for _, d in ipairs(util.uniq(searchDirs)) do
            if fs.isdir(d) then
                for _, name in ipairs(fs.listdir(d) or {}) do
                    if name:match("^libcudart%.so") or name:match("^cudart64_.*%.dll$") or name:match("^libcudart.*%.dylib$") then
                        local src = util.join(d, name)
                        local dst = util.join(libDir, name)
                        if fs.isfile(src) and not fs.exists(dst) then
                            fs.copy(fs.realpath(src) or src, dst)
                            copied[#copied + 1] = name
                        end
                    end
                end
                if #copied > 0 then break end
            end
        end
        if #copied == 0 then
            error("E_EXTERNAL_TOOL_MISSING: libcudart runtime library not found under CUDA_HOME / standard CUDA paths")
        end
        return {
            scope = "store",
            portable = true,
            libdirs = { libDir },
            libs = { "cudart" },
            runtime_files = copied,
        }
    end,
}

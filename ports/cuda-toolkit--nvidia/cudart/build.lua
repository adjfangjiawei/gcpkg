-- Lightweight CUDA Runtime Sub-Port (`ports/cuda-toolkit--nvidia/cudart`) (Boundaries #24, #55, #87).
-- Supports both `mode=binary` (NVIDIA official redistrib archive into Store) and `mode=external`
-- (copies ONLY `libcudart.so*` / `cudart64_*.dll` via `plugins/channels/external`).
-- Binds host GPU driver strictly via deferred `runtime_contracts: [@gpu-driver]`.
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local function copy_cudart_from_dirs(fs, dirs, libDir)
    local copied = {}
    for _, d in ipairs(util.uniq(dirs)) do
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
    return copied
end

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local fs = ctx.fs
        local libDir = util.join(ctx.prefix, "lib")
        local incDir = util.join(ctx.prefix, "include")
        fs.mkdirs(libDir)

        if ctx.mode == "binary" then
            local acq = ctx.use("plugins/acquire/source-acquire")
            local srcDir = acq.prepare(ctx.mode_def.source, ctx.src_dir, {
                scope = { has = function(_, c) return ctx.has(c) end, use = function(_, c) return ctx.use(c) end },
                cache_dir = ctx.cache_dir,
                port_dir = ctx.port_dir,
                log = ctx.log,
            })
            local copied = copy_cudart_from_dirs(fs, {
                util.join(srcDir, "lib"),
                util.join(srcDir, "lib64"),
                util.join(srcDir, "bin"),
            }, libDir)
            if fs.isdir(util.join(srcDir, "include")) then
                fs.copy_tree(util.join(srcDir, "include"), incDir)
            end
            if #copied == 0 then
                error("E_ARTIFACT_CONTENT_CONFLICT: binary archive for ports/cuda-toolkit--nvidia/cudart contained no libcudart")
            end
            return {
                scope = "store",
                portable = true,
                includes = fs.isdir(incDir) and { incDir } or {},
                libdirs = { libDir },
                libs = { "cudart" },
                runtime_files = copied,
            }
        end

        local ext = ctx.use("plugins/channels/external")
        local facts = yaml.parse(fs.read(util.join(ctx.port_dir, "facts.yaml")) or "") or {}
        local probed = ext.bind_external(ctx, util.merge(ctx.mode_def and ctx.mode_def.probe or {}, {
            binaries = {},
            optional_binaries = true,
        }))
        local root = probed.sdk_root
        local searchDirs = {}
        if root then
            searchDirs[#searchDirs + 1] = util.join(root, "lib64")
            searchDirs[#searchDirs + 1] = util.join(root, "lib")
            searchDirs[#searchDirs + 1] = util.join(root, "bin")
        end
        for _, d in ipairs(facts.fallback_libdirs or {}) do
            searchDirs[#searchDirs + 1] = d
        end
        local copied = copy_cudart_from_dirs(fs, searchDirs, libDir)
        if #copied == 0 then
            error("E_EXTERNAL_TOOL_MISSING: libcudart runtime library not found; use --mode ports/cuda-toolkit--nvidia/cudart=binary or install CUDA")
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

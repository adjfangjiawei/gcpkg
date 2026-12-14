-- Lightweight AMD HIP Runtime Sub-Port (`ports/rocm--amd/hip-runtime`).
local util = require("gcpkg.util")

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local fs = ctx.fs
        if ctx.mode == "apt" then
            local ch = ctx.use("plugins/channels/apt")
            return ch.install(ctx, ctx.mode_def.channel)
        end
        local ext = ctx.use("plugins/channels/external")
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
            searchDirs[#searchDirs + 1] = util.join(root, "lib")
            searchDirs[#searchDirs + 1] = util.join(root, "lib64")
        end
        for _, d in ipairs(util.uniq(searchDirs)) do
            if fs.isdir(d) then
                for _, name in ipairs(fs.listdir(d) or {}) do
                    if name:match("^libamdhip64%.so") then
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
            error("E_EXTERNAL_TOOL_MISSING: libamdhip64 runtime library not found under ROCM_PATH")
        end
        return {
            scope = "store",
            portable = true,
            libdirs = { libDir },
            libs = { "amdhip64" },
            runtime_files = copied,
        }
    end,
}

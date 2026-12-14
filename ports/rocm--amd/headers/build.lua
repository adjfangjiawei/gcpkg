-- Atomic header-only sub-port for AMD ROCm / HIP headers (`ports/rocm--amd/headers`).
local util = require("gcpkg.util")

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local fs = ctx.fs
        if ctx.mode == "external" then
            local ext = ctx.use("plugins/channels/external")
            return ext.bind_external(ctx, ctx.mode_def and ctx.mode_def.probe or {})
        end
        local acq = ctx.use("plugins/acquire/source-acquire")
        local srcDir = acq.prepare(ctx.mode_def.source, ctx.src_dir, {
            scope = { has = function(_, c) return ctx.has(c) end, use = function(_, c) return ctx.use(c) end },
            cache_dir = ctx.cache_dir,
            port_dir = ctx.port_dir,
            log = ctx.log,
        })
        local incDst = util.join(ctx.prefix, "include")
        fs.mkdirs(incDst)
        if fs.isdir(util.join(srcDir, "include")) then
            fs.copy_tree(util.join(srcDir, "include"), incDst)
        end
        return {
            scope = "store",
            portable = true,
            includes = { incDst },
        }
    end,
}

-- ports/describe--boostorg -- Pure atomic header-only Boost.Describe install (ZERO CMake, ZERO host PATH).
local util = require("gcpkg.util")

return {
    build = function(ctx)
        local fs = ctx.fs
        local acq = ctx.use("plugins/acquire/source-acquire")
        local pc = ctx.has("plugins/toolchain/pkgconfig") and ctx.use("plugins/toolchain/pkgconfig") or nil
        local srcDir = acq.prepare(ctx.mode_def.source, ctx.src_dir, {
            scope = { has = function(_, c) return ctx.has(c) end, use = function(_, c) return ctx.use(c) end },
            cache_dir = ctx.cache_dir,
            port_dir = ctx.port_dir,
            log = ctx.log,
        })
        local incDst = util.join(ctx.prefix, "include")
        fs.mkdirs(incDst)
        if not (ctx.features and ctx.features["no-headers"] == true) then
            fs.copy_tree(util.join(srcDir, "include"), incDst)
        end
        if pc then
            pc.write_pc({
                prefix = ctx.prefix,
                name = "boost_describe",
                version = ctx.version,
                description = "Boost.Describe C++14 reflection library (header-only)",
                libs = {},
                cflags = "-I${includedir}",
            })
        end
        return {
            scope = "store",
            portable = true,
            exports_link_artifacts = false,
            includes = { incDst },
            libdirs = {},
            libs = {},
            binaries = {},
        }
    end,
}

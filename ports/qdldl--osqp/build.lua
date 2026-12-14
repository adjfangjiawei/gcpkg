-- qdldl 0.1.9 -- gcpkg atomic port definition.
local util = require("gcpkg.util")

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        if ctx.mode and ctx.mode ~= "source" and ctx.mode ~= "builtin" then
            if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
                local _ch = ctx.use(ctx.mode_def.channel.provider)
                return (_ch.install or _ch.install_pkg)(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
            elseif ctx.mode == "external" then
                return ctx.use("plugins/channels/external").bind_external(ctx, (ctx.mode_def and ctx.mode_def.probe) or {})
            end
        end
        local recipe = ctx.use("plugins/recipe")
        local fs = ctx.fs
        local _spec = (function()
return recipe.cmake {
    cmake = { defines = {} },
    post_install = function(ctx)
        -- Also install clean source tree so downstream FetchContent consumers
        -- (such as osqp) can consume qdldl completely offline via
        -- FETCHCONTENT_SOURCE_DIR_QDLDL.
        local srcDst = util.join(ctx.prefix, "share", "qdldl-src")
        fs.mkdirs(srcDst)
        ctx.exec({ "cp", "-a", ctx.src .. "/.", srcDst }, { log = ctx.log })
    end,
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/qdldl" },
        libdirs = { "@LIBDIR@" },
        libs = { "qdldl" },
        binaries = {},
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}

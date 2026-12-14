-- eudev 3.3.0 -- gcpkg port definition.
-- Static libudev only; programs and optional host libraries are disabled.
-- License files are installed under share/doc/eudev by gcpkg.port_helpers.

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
        local helpers = ctx.use("plugins/recipe").helpers
        local _spec = (function()
return recipe.autotools {
    pre_build = function(ctx)
        local fs = ctx.fs
        local util = require("gcpkg.util")
        if not fs.isfile(util.join(ctx.src, "configure")) then
            ctx.exec({ "autoreconf", "-fi" }, { cwd = ctx.src, log = ctx.log })
        end
    end,
    autotools = {
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "udev" },
        binaries = {},
        link_flags = { "-lpthread", "-lrt", "-lm" },
    },
    post_install = function(ctx) helpers.license(ctx, { "COPYING" }) end,
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}

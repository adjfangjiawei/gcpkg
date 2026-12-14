-- X Display Manager Control Protocol library
-- gcpkg port definition.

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
        local _spec = (function()
return recipe.autotools {
    pre_build = function(ctx)
        -- glibc 2.36+ declares arc4random_buf in <stdlib.h> under _DEFAULT_SOURCE;
        -- C99 triplet facts report arc4random_buf=no, so pass HAVE_ARC4RANDOM_BUF=1
        -- so Key.c uses libc's arc4random_buf rather than a conflicting static fallback.
        local prev = ctx.env.CPPFLAGS or ""
        if not prev:find("HAVE_ARC4RANDOM_BUF", 1, true) then
            ctx.env.CPPFLAGS = (prev ~= "" and (prev .. " ") or "") .. "-DHAVE_ARC4RANDOM_BUF=1"
        end
    end,
    autotools = {
        args = { "--disable-docs", "--disable-unit-tests" },
    },
    exports = {
      includes = { "@PREFIX@/include" },
      libdirs = { "@LIBDIR@" },
      libs = { "Xdmcp" }
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}

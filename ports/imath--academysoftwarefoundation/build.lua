-- Imath 3.1.12 -- gcpkg port definition.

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
        local libdir = ctx.prefix .. "/lib"
        if fs.isfile(libdir .. "/libImath-3_1.a") and not fs.isfile(libdir .. "/libImath.a") then
            ctx.exec({ "ln", "-sf", "libImath-3_1.a", libdir .. "/libImath.a" }, { log = ctx.log })
        end
        if fs.isfile(libdir .. "/libImath-3_1.so") and not fs.isfile(libdir .. "/libImath.so") then
            ctx.exec({ "ln", "-sf", "libImath-3_1.so", libdir .. "/libImath.so" }, { log = ctx.log })
        end
    end,
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/Imath" },
        libdirs = { "@LIBDIR@" },
        libs = { "Imath" },
        binaries = {},
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}

-- SDL2 2.32.2 -- gcpkg port definition.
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
    pre_build = function(ctx)
        -- Modern X11/Xlib.h already defines XGenericEventCookie whenever GenericEvent is present.
        local h = util.join(ctx.src, "src", "video", "x11", "SDL_x11xinput2.h")
        local txt = fs.read(h)
        if txt and not txt:find("#if !defined(GenericEvent)", 1, true) then
            local patched = txt:gsub(
                "typedef struct XGenericEventCookie XGenericEventCookie;",
                "#if !defined(GenericEvent)\ntypedef struct XGenericEventCookie XGenericEventCookie;\n#endif",
                1
            )
            fs.write(h, patched)
        end
    end,
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/SDL2" },
        libdirs = { "@LIBDIR@" },
        libs = { "SDL2" },
        link_flags = { "-lm", "-ldl", "-lpthread" },
        binaries = { "@PREFIX@/bin" },
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}

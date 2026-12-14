-- libquickjs 2025-04-26 -- atomic QuickJS embeddable ES2023 C library (no CLI binaries).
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
return recipe.make {
    pre_build = function(ctx)
        local mf = util.join(ctx.src, "Makefile")
        local txt = fs.read(mf)
        if txt and not txt:find("install-lib:", 1, true) then
            local addon = [[

install-lib: libquickjs.a
	mkdir -p "$(PREFIX)/lib/quickjs" "$(PREFIX)/include/quickjs"
	cp -f libquickjs.a "$(PREFIX)/lib/quickjs/libquickjs.a"
	ln -sf quickjs/libquickjs.a "$(PREFIX)/lib/libquickjs.a"
	cp -f quickjs.h quickjs-libc.h "$(PREFIX)/include/quickjs/"
]]
            fs.write(mf, txt .. addon)
        end
    end,
    make = {
        vars = function(ctx)
            return {
                PREFIX = ctx.prefix,
                CONFIG_CLANG = "y",
            }
        end,
        targets = { "libquickjs.a" },
        install_target = "install-lib",
    },
    exports = {
        includes = { "@PREFIX@/include/quickjs", "@PREFIX@/include" },
        libdirs = { "@PREFIX@/lib", "@PREFIX@/lib/quickjs" },
        libs = { "quickjs" },
        link_flags = { "-lm", "-ldl", "-lpthread" },
        binaries = {},
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}

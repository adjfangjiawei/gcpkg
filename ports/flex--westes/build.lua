-- flex 2.6.4 -- self-contained build/codegen tool port.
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
return recipe.autotools {
    pre_build = function(ctx)
        -- Avoid recursing into `tests` (where `tableopts.sh > tableopts.am`
        -- triggers missing `automake-1.15` on release tarballs) and `doc`.
        local mfin = util.join(ctx.src, "Makefile.in")
        local txt = fs.read(mfin)
        if txt then
            txt = txt:gsub("SUBDIRS =[^\n]*\n%s+src%s*\\\n%s+doc%s*\\\n%s+examples%s*\\\n%s+po%s*\\\n%s+tests%s*\\\n%s+tools", "SUBDIRS = src")
            fs.write(mfin, txt)
        end
    end,
    autotools = { args = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        binaries = { "@PREFIX@/bin" },
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}

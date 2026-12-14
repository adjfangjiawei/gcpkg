-- libgif 5.2.2 -- atomic GIF encoding/decoding library (no CLI utilities).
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
        local fs = ctx.fs
        local _spec = (function()
return {
    build = function(ctx)
        local j = tostring(ctx.jobs or 4)
        local cc = "CC=" .. ctx.env.CC
        local opts = ctx.options or {}
        local mo = ctx.manifest_options or {}
        local vars = util.merge(mo.vars or {}, opts.vars or {})
        local link = ctx.linkage and ctx.linkage() or "static"
        local target = (link == "shared") and "libgif.so" or "libgif.a"
        local bcmd = { "make", "-j" .. j, cc, target }
        for _, k in ipairs(util.keys(vars)) do
            if tostring(vars[k]) ~= "" then
                bcmd[#bcmd + 1] = k .. "=" .. tostring(vars[k])
            end
        end
        ctx.exec(bcmd, { cwd = ctx.src, log = ctx.log })
        local incdir = util.join(ctx.prefix, "include")
        local libdir = util.join(ctx.prefix, "lib")
        fs.mkdirs(incdir)
        fs.mkdirs(libdir)
        ctx.exec({ "cp", "-f", util.join(ctx.src, "gif_lib.h"), util.join(incdir, "gif_lib.h") }, { log = ctx.log })
        if link == "shared" then
            ctx.exec({ "cp", "-f", util.join(ctx.src, "libgif.so"), util.join(libdir, "libgif.so.7.2.0") }, { log = ctx.log })
            ctx.exec({ "ln", "-sf", "libgif.so.7.2.0", util.join(libdir, "libgif.so.7") }, { log = ctx.log })
            ctx.exec({ "ln", "-sf", "libgif.so.7", util.join(libdir, "libgif.so") }, { log = ctx.log })
        else
            ctx.exec({ "cp", "-f", util.join(ctx.src, "libgif.a"), util.join(libdir, "libgif.a") }, { log = ctx.log })
        end
        return {
            includes = { incdir },
            libdirs = { libdir },
            libs = { "gif" },
            binaries = {},
        }
    end,
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}

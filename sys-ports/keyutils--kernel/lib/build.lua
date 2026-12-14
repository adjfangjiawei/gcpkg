-- libkeyutils 1.6.3 -- atomic Linux kernel keyring C library (no CLI utilities).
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
        local cc = ctx.env.CC or "cc"
        local ar = ctx.env.AR or "ar"
        local link = ctx.linkage and ctx.linkage() or "static"
        local incdir = util.join(ctx.prefix, "include")
        local libdir = util.join(ctx.prefix, "lib")
        fs.mkdirs(incdir)
        fs.mkdirs(libdir)
        ctx.exec({ "cp", "-f", util.join(ctx.src, "keyutils.h"), util.join(incdir, "keyutils.h") }, { log = ctx.log })
        local obj = util.join(ctx.src, "_keyutils.o")
        ctx.exec({
            cc, "-O2", "-fPIC", "-I" .. ctx.src,
            '-DPKGBUILD="gcpkg"',
            '-DPKGVERSION="keyutils-1.6.3"',
            '-DAPIVERSION="libkeyutils-1.10"',
            "-c", util.join(ctx.src, "keyutils.c"),
            "-o", obj,
        }, { cwd = ctx.src, log = ctx.log })
        if link == "shared" then
            ctx.exec({
                cc, "-shared", "-Wl,-soname,libkeyutils.so.1", obj,
                "-o", util.join(libdir, "libkeyutils.so.1.10"),
            }, { cwd = ctx.src, log = ctx.log })
            ctx.exec({ "ln", "-sf", "libkeyutils.so.1.10", util.join(libdir, "libkeyutils.so.1") }, { log = ctx.log })
            ctx.exec({ "ln", "-sf", "libkeyutils.so.1", util.join(libdir, "libkeyutils.so") }, { log = ctx.log })
        else
            ctx.exec({ ar, "rcs", util.join(libdir, "libkeyutils.a"), obj }, { cwd = ctx.src, log = ctx.log })
        end
        return {
            includes = { incdir },
            libdirs = { libdir },
            libs = { "keyutils" },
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

-- libi2c 4.4 -- atomic Linux I2C SMBus C library (libi2c, without CLI tools).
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
        local incdir = util.join(ctx.prefix, "include", "i2c")
        local libdir = util.join(ctx.prefix, "lib")
        fs.mkdirs(incdir)
        fs.mkdirs(libdir)
        ctx.exec({ "cp", "-f", util.join(ctx.src, "include", "i2c", "smbus.h"), util.join(incdir, "smbus.h") }, { log = ctx.log })
        local src = util.join(ctx.src, "lib", "smbus.c")
        local obj = util.join(ctx.src, "_smbus.o")
        ctx.exec({ cc, "-O2", "-fPIC", "-I" .. util.join(ctx.src, "include"), "-c", src, "-o", obj }, { cwd = ctx.src, log = ctx.log })
        if link == "shared" then
            ctx.exec({ cc, "-shared", "-Wl,-soname,libi2c.so.0", obj, "-o", util.join(libdir, "libi2c.so.0.1.1") }, { cwd = ctx.src, log = ctx.log })
            ctx.exec({ "ln", "-sf", "libi2c.so.0.1.1", util.join(libdir, "libi2c.so.0") }, { log = ctx.log })
            ctx.exec({ "ln", "-sf", "libi2c.so.0", util.join(libdir, "libi2c.so") }, { log = ctx.log })
        else
            ctx.exec({ ar, "rcs", util.join(libdir, "libi2c.a"), obj }, { cwd = ctx.src, log = ctx.log })
        end
        return {
            includes = { util.join(ctx.prefix, "include") },
            libdirs = { libdir },
            libs = { "i2c" },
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

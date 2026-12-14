-- mongoose 7.15 -- gcpkg port definition.
-- Single-file embedded networking library; compiled via gcpkg's CC interceptor.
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
        local incdir = util.join(ctx.prefix, "include")
        local libdir = util.join(ctx.prefix, "lib")
        fs.mkdirs(incdir)
        fs.mkdirs(libdir)
        local opt = ctx.options or {}
        local linkage = ctx.linkage and ctx.linkage() or "static"
        local bt = ctx.build_type and ctx.build_type() or "Release"
        local optFlag = tostring(bt):lower() == "debug" and "-O0" or "-O2"
        local tlsMap = {
            none = "MG_TLS_NONE", builtin = "MG_TLS_BUILTIN",
            openssl = "MG_TLS_OPENSSL", mbedtls = "MG_TLS_MBEDTLS",
            custom = "MG_TLS_CUSTOM",
        }
        local tlsOpt = tostring(ctx.option("tls", "none")):lower()
        local tlsMacro = tlsMap[tlsOpt] or tlsOpt
        local cflags = { optFlag, "-g", "-fPIC", "-DMG_TLS=" .. tlsMacro, "-I", ctx.src }
        if ctx.option("ipv6", false) then cflags[#cflags + 1] = "-DMG_ENABLE_IPV6=1" end
        if ctx.option("ssi", false) then cflags[#cflags + 1] = "-DMG_ENABLE_SSI=1" end
        if ctx.option("fs", true) == false then cflags[#cflags + 1] = "-DMG_ENABLE_POSIX_FS=0" end
        for _, d in ipairs(ctx.defines or {}) do cflags[#cflags + 1] = "-D" .. tostring(d) end
        for _, inc in ipairs(ctx.includes or {}) do cflags[#cflags + 1] = "-I" .. tostring(inc) end
        cflags = ctx.all_args(cflags)

        local obj = util.join(ctx.build_dir, "mongoose_c.o")
        local cmd = util.concat({ ctx.compiler.wrapper_cc, "-c" }, cflags,
                                { util.join(ctx.src, "mongoose.c"), "-o", obj })
        ctx.record({ directory = ctx.src, file = util.join(ctx.src, "mongoose.c"),
                     arguments = cmd, output = obj, tag = ctx.key })
        ctx.exec(cmd, { cwd = ctx.src, log = ctx.log })
        if linkage ~= "shared" then
            ctx.exec({ "ar", "rcs", util.join(libdir, "libmongoose.a"), obj },
                     { cwd = ctx.src, log = ctx.log })
        end
        if linkage == "shared" or linkage == "both" then
            ctx.exec({ ctx.compiler.wrapper_cc, "-shared", obj, "-o", util.join(libdir, "libmongoose.so") },
                     { cwd = ctx.src, log = ctx.log })
        end
        ctx.exec({ "cp", "-a", util.join(ctx.src, "mongoose.h"), incdir }, { log = ctx.log })
        return {
            includes = { incdir }, libdirs = { libdir },
            libs = { "mongoose" }, binaries = {},
            defines = { "MG_TLS=" .. tlsMacro },
        }
    end,
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}

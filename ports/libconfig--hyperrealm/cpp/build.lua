-- libconfig-cpp 1.7.3 -- atomic C++ bindings (libconfig++) linking libconfig-c.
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
        local dep = assert(ctx.dep("libconfig--hyperrealm/c"), "gcpkg: libconfig-cpp requires libconfig-c")
        local incdir = util.join(ctx.prefix, "include")
        local libdir = util.join(ctx.prefix, "lib")
        fs.mkdirs(incdir)
        fs.mkdirs(libdir)
        ctx.exec({ "cp", "-f", util.join(ctx.src, "lib", "libconfig.h++"), util.join(incdir, "libconfig.h++") }, { log = ctx.log })
        ctx.exec({ "cp", "-f", util.join(ctx.src, "lib", "libconfig.hh"), util.join(incdir, "libconfig.hh") }, { log = ctx.log })
        local cxx = ctx.env.CXX or "c++"
        local ar = ctx.env.AR or "ar"
        local obj = util.join(ctx.src, "_libconfigcpp.o")
        local link = ctx.linkage and ctx.linkage() or "static"
        ctx.exec({
            cxx, "-std=c++17", "-O2", "-fPIC",
            "-DLIBCONFIGXX_STATIC", "-DLIBCONFIG_STATIC",
            "-I" .. util.join(dep.prefix, "include"),
            "-I" .. util.join(ctx.src, "lib"),
            "-c", util.join(ctx.src, "lib", "libconfigcpp.cc"),
            "-o", obj,
        }, { cwd = ctx.src, log = ctx.log })
        if link == "shared" then
            ctx.exec({
                cxx, "-shared", "-Wl,-soname,libconfig++.so.11", obj,
                "-L" .. util.join(dep.prefix, "lib"), "-lconfig",
                "-o", util.join(libdir, "libconfig++.so.11"),
            }, { cwd = ctx.src, log = ctx.log })
            ctx.exec({ "ln", "-sf", "libconfig++.so.11", util.join(libdir, "libconfig++.so") }, { log = ctx.log })
        else
            ctx.exec({ ar, "rcs", util.join(libdir, "libconfig++.a"), obj }, { cwd = ctx.src, log = ctx.log })
        end
        return { includes = { incdir }, libdirs = { libdir }, libs = { "config++" }, binaries = {} }
    end,
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}

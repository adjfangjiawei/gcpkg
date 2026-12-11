-- libconfig-cpp 1.7.3 -- atomic C++ bindings (libconfig++) linking libconfig-c.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "libconfig--hyperrealm/cpp",
    version = "1.7.3",
    license = "LGPL-2.1",
    homepage = "https://hyperrealm.github.io/libconfig/",
    description = "Structured configuration file parser (atomic C++ wrapper linking libconfig-c)",
    source = {
        url = "https://codeload.github.com/hyperrealm/libconfig/tar.gz/refs/tags/v1.7.3",
        sha256 = "68757e37c567fd026330c8a8449aa5f9cac08a642f213f2687186b903bd7e94e",
        strip = 1,
    },
    dependencies = { "libconfig--hyperrealm/c" },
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

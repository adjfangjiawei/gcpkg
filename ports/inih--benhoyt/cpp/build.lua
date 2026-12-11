-- inih-cpp r58 -- atomic C++ INIReader wrapper library (depends on libinih).
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "inih--benhoyt/cpp",
    version = "r58",
    license = "BSD-3-Clause",
    homepage = "https://github.com/benhoyt/inih",
    description = "Atomic C++ INIReader wrapper library (libINIReader + INIReader.h, depends on libinih)",
    source = {
        url = "https://codeload.github.com/benhoyt/inih/tar.gz/refs/tags/r58",
        sha256 = "e79216260d5dffe809bda840be48ab0eec7737b2bb9f02d2275c1b46344ea7b7",
        strip = 1,
    },
    dependencies = { "inih--benhoyt/lib" },
    build = function(ctx)
        local libinih = assert(ctx.dep("inih--benhoyt/lib"), "gcpkg: inih-cpp requires libinih")
        local inc = util.join(libinih.prefix, "include")
        local libdir = util.join(ctx.prefix, "lib")
        local incdir = util.join(ctx.prefix, "include")
        fs.mkdirs(libdir)
        fs.mkdirs(incdir)
        ctx.exec({ "cp", "-f", util.join(ctx.src, "cpp", "INIReader.h"), util.join(incdir, "INIReader.h") }, { log = ctx.log })
        local cxx = ctx.env.CXX or "c++"
        local ar = ctx.env.AR or "ar"
        local obj = util.join(ctx.src, "_INIReader.o")
        local link = ctx.linkage and ctx.linkage() or "static"
        ctx.exec({
            cxx, "-std=c++17", "-O2", "-fPIC",
            "-I" .. inc,
            "-I" .. util.join(ctx.src, "cpp"),
            "-c", util.join(ctx.src, "cpp", "INIReader.cpp"),
            "-o", obj,
        }, { cwd = ctx.src, log = ctx.log })
        if link == "shared" then
            ctx.exec({
                cxx, "-shared", "-Wl,-soname,libINIReader.so.0", obj,
                "-L" .. util.join(libinih.prefix, "lib"), "-linih",
                "-o", util.join(libdir, "libINIReader.so.0"),
            }, { cwd = ctx.src, log = ctx.log })
            ctx.exec({ "ln", "-sf", "libINIReader.so.0", util.join(libdir, "libINIReader.so") }, { log = ctx.log })
        else
            ctx.exec({ ar, "rcs", util.join(libdir, "libINIReader.a"), obj }, { cwd = ctx.src, log = ctx.log })
        end
        return {
            includes = { incdir },
            libdirs = { libdir },
            libs = { "INIReader" },
            binaries = {},
        }
    end,
}

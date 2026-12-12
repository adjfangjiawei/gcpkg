-- inih-cpp r58 -- atomic C++ INIReader wrapper library (depends on libinih).
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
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

-- gtest-main 1.15.2 -- atomic GoogleTest default main() entry library (links gtest-core).
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return {
    name = "googletest--google/gtest/main",
    version = "1.15.2",
    license = "BSD-3-Clause",
    homepage = "https://google.github.io/googletest/",
    description = "Atomic GoogleTest gtest_main entry-point library (depends on gtest-core)",
    source = { url = "https://codeload.github.com/google/googletest/tar.gz/refs/tags/v1.15.2", strip = 1 },
    dependencies = { "googletest--google/gtest/core" },
    build = function(ctx)
        local core = assert(ctx.dep("googletest--google/gtest/core"), "gcpkg: gtest-main requires gtest-core")
        local inc = util.join(core.prefix, "include")
        local libdir = util.join(ctx.prefix, "lib")
        fs.mkdirs(libdir)
        local obj = util.join(ctx.src, "_gtest_main.o")
        local cxx = ctx.env.CXX or "c++"
        local ar = ctx.env.AR or "ar"
        ctx.exec({
            cxx, "-std=c++17", "-O2", "-fPIC",
            "-I" .. inc,
            "-c", util.join(ctx.src, "googletest", "src", "gtest_main.cc"),
            "-o", obj,
        }, { cwd = ctx.src, log = ctx.log })
        ctx.exec({ ar, "rcs", util.join(libdir, "libgtest_main.a"), obj }, { cwd = ctx.src, log = ctx.log })
        return {
            includes = {},
            libdirs = { libdir },
            libs = { "gtest_main" },
            link_flags = { "-lpthread" },
            binaries = {},
        }
    end,
}

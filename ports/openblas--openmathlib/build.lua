-- OpenBLAS 0.3.29 -- official Makefile build (avoids experimental CMake try_compile getarch).
local recipe = require("gcpkg.recipe")

return recipe.make {
    name = "openblas--openmathlib",
    version = "0.3.29",
    license = "BSD-3-Clause",
    homepage = "https://www.openblas.net",
    description = "Optimized BLAS and LAPACK linear algebra library",
    source = {
        url = "https://codeload.github.com/OpenMathLib/OpenBLAS/tar.gz/refs/tags/v0.3.29",
        strip = 1,
    },
    dependencies = {},
    make = {
        vars = function(ctx)
            local link = ctx.linkage and ctx.linkage() or "static"
            local v = {
                PREFIX = ctx.prefix,
                HOSTCC = ctx.compiler.cc or "cc",
            }
            if link == "static" then
                v.NO_SHARED = "1"
            else
                v.NO_STATIC = "1"
            end
            return v
        end,
        targets = { "libs" },
        install_target = "install",
    },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/openblas" },
        libdirs = { "@LIBDIR@" },
        libs = { "openblas", "pthread", "m" },
        binaries = {},
    },
}

-- OpenBLAS 0.3.29 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "openblas",
    version = "0.3.29",
    license = "BSD-3-Clause",
    homepage = "https://www.openblas.net",
    description = "Optimized BLAS and LAPACK linear algebra library",
    source = {
        url = "https://codeload.github.com/OpenMathLib/OpenBLAS/tar.gz/refs/tags/v0.3.29",
        strip = 1,
    },
    dependencies = {},
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/openblas" },
        libdirs = { "@LIBDIR@" },
        libs = { "openblas" },
        binaries = {},
    },
}

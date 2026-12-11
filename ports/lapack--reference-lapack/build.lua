-- lapack 3.12.1 -- Reference LAPACK + BLAS + CBLAS + LAPACKE (shared .so default for Fortran ABI safety).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "lapack--reference-lapack",
    version = "3.12.1",
    license = "BSD-3-Clause",
    homepage = "https://netlib.org/lapack/",
    description = "Reference LAPACK, BLAS, CBLAS, and LAPACKE dense linear algebra libraries",
    abi_surface = "c",
    compiler_policy = "gcc-only",
    source = {
        url = "https://codeload.github.com/Reference-LAPACK/lapack/tar.gz/refs/tags/v3.12.1",
        strip = 1,
    },
    dependencies = { "gcc--gnu/gfortran" },
    cmake = {
        defines = {
            BUILD_SHARED_LIBS = "ON",
            BUILD_TESTING = "OFF",
            CBLAS = "ON",
            LAPACKE = "ON",
            BUILD_DEPRECATED = "ON",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "lapacke", "lapack", "cblas", "blas" },
        link_flags = { "-lm" },
    },
}

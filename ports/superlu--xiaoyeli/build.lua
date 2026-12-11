-- superlu 7.0.1 -- Supernodal LU direct solver for sparse linear systems (pure C, Clang static).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "superlu--xiaoyeli",
    version = "7.0.1",
    license = "BSD-3-Clause",
    homepage = "https://portal.nersc.gov/project/sparse/superlu/",
    description = "SuperLU general-purpose C library for direct solution of large sparse nonsymmetric linear systems",
    abi_surface = "c",
    source = {
        url = "https://codeload.github.com/xiaoyeli/superlu/tar.gz/refs/tags/v7.0.1",
        strip = 1,
    },
    dependencies = { "openblas--openmathlib" },
    cmake = {
        defines = {
            BUILD_SHARED_LIBS = "OFF",
            enable_tests = "OFF",
            enable_examples = "OFF",
            enable_internal_blaslib = "OFF",
            enable_fortran = "OFF",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "superlu" },
        link_flags = { "-lm" },
    },
}

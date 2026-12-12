-- lapack 3.12.1 -- Reference LAPACK + BLAS + CBLAS + LAPACKE (shared .so default for Fortran ABI safety).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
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

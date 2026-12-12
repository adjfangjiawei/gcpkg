-- scalapack 2.2.0 -- Scalable Linear Algebra PACKage (distributed MPI LAPACK).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        defines = {
            BUILD_SHARED_LIBS = "ON",
            BUILD_TESTING = "OFF",
            SCALAPACK_BUILD_TESTS = "OFF",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "scalapack" },
        link_flags = { "-lm" },
    },
}

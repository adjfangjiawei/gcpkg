-- superlu 7.0.1 -- Supernodal LU direct solver for sparse linear systems (pure C, Clang static).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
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

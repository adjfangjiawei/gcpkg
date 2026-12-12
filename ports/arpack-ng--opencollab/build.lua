-- arpack-ng 3.9.1 -- Large-scale eigenvalue problem solver (shared .so default for Fortran ABI safety).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        defines = {
            BUILD_SHARED_LIBS = "ON",
            TESTS = "OFF",
            EXAMPLES = "OFF",
            ICB = "ON",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "arpack" },
        link_flags = { "-lm" },
    },
}

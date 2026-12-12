-- Ceres Solver 2.2.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/ceres/internal/miniglog" },
        libdirs = { "@LIBDIR@" },
        libs = { "ceres" },
        link_flags = { "-lpthread", "-lm" },
        binaries = {},
    },
}

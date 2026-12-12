-- armadillo 14.2.3 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        configure_budget = 60,
        defines = {
            ALLOW_FLEXIBLAS_LINUX = "OFF",
            CMAKE_DISABLE_FIND_PACKAGE_HDF5 = "ON",
            CMAKE_DISABLE_FIND_PACKAGE_ARPACK = "ON",
            CMAKE_DISABLE_FIND_PACKAGE_SuperLU = "ON",
            CMAKE_DISABLE_FIND_PACKAGE_MKL = "ON",
        },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "armadillo" },
        binaries = {},
    },
}

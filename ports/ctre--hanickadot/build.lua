-- Pure build procedure for ctre--hanickadot (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        include = "ctre.hpp",
        cxx = true,
        cmake_package = "ctre",
        cmake_target = "ctre::ctre",
        pc_name = "ctre",
        license_files = { "LICENSE" },
    },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = {}, binaries = {} },
}

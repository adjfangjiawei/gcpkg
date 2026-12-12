-- Pure build procedure for immer--arximboldi (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "immer", dst = "immer" } },
        include = "immer/vector.hpp",
        cxx = true,
        cmake_package = "Immer",
        cmake_target = "immer",
        pc_name = "immer",
        license_files = { "LICENSE" },
    },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = {}, binaries = {} },
}

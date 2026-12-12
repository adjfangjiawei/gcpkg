-- Pure build procedure for cereal--uscilab (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "include/cereal", dst = "cereal" } },
        include = "cereal/cereal.hpp",
        cxx = true,
        cmake_package = "cereal",
        cmake_target = "cereal::cereal",
        pc_name = "cereal",
        license_files = { "LICENSE" },
    },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = {}, binaries = {} },
}

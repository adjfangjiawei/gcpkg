-- Pure build procedure for entt--skypjack (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "src/entt", dst = "entt" } },
        include = "entt/entt.hpp",
        cxx = true,
        cmake_package = "EnTT",
        cmake_target = "EnTT::EnTT",
        pc_name = "entt",
        license_files = { "LICENSE" },
    },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = {}, binaries = {} },
}

-- Pure build procedure for ordered-map--tessil (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "include/tsl", dst = "tsl" } },
        include = "tsl/ordered_map.h",
        cxx = true,
        cmake_package = "tsl-ordered-map",
        cmake_target = "tsl::ordered_map",
        pc_name = "tsl-ordered-map",
        license_files = { "LICENSE" },
    },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = {}, binaries = {} },
}

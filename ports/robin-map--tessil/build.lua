-- Pure build procedure for robin-map--tessil (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "include/tsl", dst = "tsl" } },
        include = "tsl/robin_map.h",
        cxx = true,
        cmake_package = "tsl-robin-map",
        cmake_target = "tsl::robin_map",
        pc_name = "tsl-robin-map",
        license_files = { "LICENSE" },
    },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = {}, binaries = {} },
}

-- Pure build procedure for sparse-map--tessil (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "include/tsl", dst = "tsl" } },
        include = "tsl/sparse_map.h",
        cxx = true,
        cmake_package = "tsl-sparse-map",
        cmake_target = "tsl::sparse_map",
        pc_name = "tsl-sparse-map",
        license_files = { "LICENSE" },
    },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = {}, binaries = {} },
}

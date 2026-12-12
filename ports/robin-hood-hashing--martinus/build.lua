-- Pure build procedure for robin-hood-hashing--martinus (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "src/include/robin_hood.h", dst = "robin_hood.h" } },
        include = "robin_hood.h",
        cxx = true,
        cmake_package = "robin_hood",
        cmake_target = "robin_hood::robin_hood",
        pc_name = "robin-hood-hashing",
        license_files = { "LICENSE" },
    },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = {}, binaries = {} },
}

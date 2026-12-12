-- Pure build procedure for nanoflann--jlblancoc (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "include/nanoflann.hpp", dst = "nanoflann.hpp" } },
        include = "nanoflann.hpp",
        cxx = true,
        cmake_package = "nanoflann",
        cmake_target = "nanoflann::nanoflann",
        pc_name = "nanoflann",
        license_files = { "COPYING" },
    },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = {}, binaries = {} },
}

-- Pure build procedure for cista--felixguendling (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "include/cista", dst = "cista" } },
        include = "cista/serialization.h",
        cxx = true,
        cmake_package = "cista",
        cmake_target = "cista::cista",
        pc_name = "cista",
        license_files = { "LICENSE" },
    },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = {}, binaries = {} },
}

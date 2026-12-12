-- Pure build procedure for hnswlib--nmslib (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "hnswlib", dst = "hnswlib" } },
        include = "hnswlib/hnswlib.h",
        cxx = true,
        cmake_package = "hnswlib",
        cmake_target = "hnswlib::hnswlib",
        pc_name = "hnswlib",
        license_files = { "LICENSE" },
    },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = {}, binaries = {} },
}

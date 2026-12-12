-- Pure build procedure for cpp-sort--morwenn (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "include/cpp-sort", dst = "cpp-sort" } },
        include = "cpp-sort/sorters.h",
        cxx = true,
        cmake_package = "cpp-sort",
        cmake_target = "cpp-sort::cpp-sort",
        pc_name = "cpp-sort",
        license_files = { "LICENSE.txt" },
    },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = {}, binaries = {} },
}

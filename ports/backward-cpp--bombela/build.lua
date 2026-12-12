-- Pure build procedure for backward-cpp--bombela (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "backward.hpp", dst = "backward.hpp" } },
        include = "backward.hpp",
        cxx = true,
        cmake_package = "Backward",
        cmake_target = "Backward::Backward",
        pc_name = "backward-cpp",
        license_files = { "LICENSE.txt" },
    },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = {}, binaries = {} },
}

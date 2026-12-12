-- Pure build procedure for clipp--muellan (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "include/clipp.h", dst = "clipp.h" } },
        include = "clipp.h",
        cxx = true,
        cmake_package = "clipp",
        cmake_target = "clipp::clipp",
        pc_name = "clipp",
        license_files = { "LICENSE" },
    },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = {}, binaries = {} },
}

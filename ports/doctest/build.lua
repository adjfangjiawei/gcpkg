-- Pure build procedure for doctest (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "doctest/doctest.h", dst = "doctest/doctest.h" } },
        include = "doctest/doctest.h",
        cxx = true,
        cmake_package = "doctest",
        cmake_target = "doctest::doctest",
        pc_name = "doctest",
        license_files = { "LICENSE.txt" },
    },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = {}, binaries = {} },
}

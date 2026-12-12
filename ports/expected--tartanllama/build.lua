-- Pure build procedure for expected--tartanllama (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "include/tl", dst = "tl" } },
        include = "tl/expected.hpp",
        cxx = true,
        cmake_package = "tl-expected",
        cmake_target = "tl::expected",
        pc_name = "tl-expected",
        license_files = { "COPYING" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {},
        binaries = {},
    },
}

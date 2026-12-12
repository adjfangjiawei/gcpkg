-- Pure build procedure for bitsery--fraillt (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "include/bitsery", dst = "bitsery" } },
        include = "bitsery/bitsery.h",
        cxx = true,
        cmake_package = "Bitsery",
        cmake_target = "Bitsery::bitsery",
        pc_name = "bitsery",
        license_files = { "LICENSE" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {},
        binaries = {},
    },
}

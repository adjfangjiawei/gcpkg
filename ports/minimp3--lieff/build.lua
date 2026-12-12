-- Pure build procedure for minimp3--lieff (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = {
            { src = "minimp3.h", dst = "minimp3.h" },
            { src = "minimp3_ex.h", dst = "minimp3_ex.h" },
        },
        include = "minimp3.h",
        cxx = false,
        cmake_package = "minimp3",
        cmake_target = "minimp3::minimp3",
        pc_name = "minimp3",
        license_files = { "LICENSE" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {},
        binaries = {},
    },
}

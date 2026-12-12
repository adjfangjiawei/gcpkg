-- Pure build procedure for dr-libs--mackron/mp3 (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "dr_mp3.h", dst = "dr_mp3.h" } },
        include = "dr_mp3.h",
        cxx = false,
        cmake_package = "dr_mp3",
        cmake_target = "dr_libs::mp3",
        pc_name = "dr-mp3",
        license_files = { "LICENSE" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {},
        binaries = {},
    },
}

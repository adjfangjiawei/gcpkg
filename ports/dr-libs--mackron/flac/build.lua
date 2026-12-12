-- Pure build procedure for dr-libs--mackron/flac (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "dr_flac.h", dst = "dr_flac.h" } },
        include = "dr_flac.h",
        cxx = false,
        cmake_package = "dr_flac",
        cmake_target = "dr_libs::flac",
        pc_name = "dr-flac",
        license_files = { "LICENSE" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {},
        binaries = {},
    },
}

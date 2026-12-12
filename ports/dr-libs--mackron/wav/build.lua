-- Pure build procedure for dr-libs--mackron/wav (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "dr_wav.h", dst = "dr_wav.h" } },
        include = "dr_wav.h",
        cxx = false,
        cmake_package = "dr_wav",
        cmake_target = "dr_libs::wav",
        pc_name = "dr-wav",
        license_files = { "LICENSE" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {},
        binaries = {},
    },
}

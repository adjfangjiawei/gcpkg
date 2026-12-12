-- Pure build procedure for miniaudio--mackron (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "miniaudio.h", dst = "miniaudio.h" } },
        include = "miniaudio.h",
        cxx = false,
        cmake_package = "miniaudio",
        cmake_target = "miniaudio::miniaudio",
        pc_name = "miniaudio",
        license_files = { "LICENSE" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {},
        binaries = {},
    },
}

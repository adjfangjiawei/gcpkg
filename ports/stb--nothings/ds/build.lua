-- Pure build procedure for stb--nothings/ds (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "stb_ds.h", dst = "stb_ds.h" } },
        include = "stb_ds.h",
        cxx = false,
        cmake_package = "stb_ds",
        cmake_target = "stb::ds",
        pc_name = "stb-ds",
        license_files = { "LICENSE" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {},
        binaries = {},
    },
}

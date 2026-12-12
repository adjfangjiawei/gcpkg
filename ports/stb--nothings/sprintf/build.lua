-- Pure build procedure for stb--nothings/sprintf (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "deprecated/stb_sprintf.h", dst = "stb_sprintf.h" } },
        include = "stb_sprintf.h",
        cxx = false,
        cmake_package = "stb_sprintf",
        cmake_target = "stb::sprintf",
        pc_name = "stb-sprintf",
        license_files = { "LICENSE" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {},
        binaries = {},
    },
}

-- Pure build procedure for stb--nothings/truetype (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "stb_truetype.h", dst = "stb_truetype.h" } },
        include = "stb_truetype.h",
        cxx = false,
        cmake_package = "stb_truetype",
        cmake_target = "stb::truetype",
        pc_name = "stb-truetype",
        license_files = { "LICENSE" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {},
        binaries = {},
    },
}

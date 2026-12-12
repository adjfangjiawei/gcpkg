-- Pure build procedure for stb--nothings/perlin (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "stb_perlin.h", dst = "stb_perlin.h" } },
        include = "stb_perlin.h",
        cxx = false,
        cmake_package = "stb_perlin",
        cmake_target = "stb::perlin",
        pc_name = "stb-perlin",
        license_files = { "LICENSE" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {},
        binaries = {},
    },
}

-- Pure build procedure for stb--nothings/image (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "stb_image.h", dst = "stb_image.h" } },
        include = "stb_image.h",
        cxx = false,
        cmake_package = "stb_image",
        cmake_target = "stb::image",
        pc_name = "stb-image",
        license_files = { "LICENSE" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {},
        binaries = {},
    },
}

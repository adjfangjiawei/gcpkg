-- Pure build procedure for stb--nothings/image-write (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "stb_image_write.h", dst = "stb_image_write.h" } },
        include = "stb_image_write.h",
        cxx = false,
        cmake_package = "stb_image_write",
        cmake_target = "stb::image_write",
        pc_name = "stb-image-write",
        license_files = { "LICENSE" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {},
        binaries = {},
    },
}

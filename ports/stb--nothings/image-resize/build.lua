-- Pure build procedure for stb--nothings/image-resize (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "deprecated/stb_image_resize2.h", dst = "stb_image_resize2.h" }, { src = "deprecated/stb_image_resize.h", dst = "stb_image_resize.h" } },
        include = "stb_image_resize2.h",
        cxx = false,
        cmake_package = "stb_image_resize",
        cmake_target = "stb::image_resize",
        pc_name = "stb-image-resize",
        license_files = { "LICENSE" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {},
        binaries = {},
    },
}

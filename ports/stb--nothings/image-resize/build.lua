-- stb-image-resize 4e9b368 -- atomic header component port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "deprecated/stb_image_resize2.h", dst = "stb_image_resize2.h" }, { src = "deprecated/stb_image_resize.h", dst = "stb_image_resize.h" } },
        include = "stb_image_resize2.h",
        cxx = false,
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}

-- stb-image-resize 4e9b368 -- atomic header component port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "stb--nothings/image-resize",
    version = "4e9b368",
    license = "MIT OR Unlicense",
    homepage = "https://github.com/nothings/stb",
    description = "Single-header high-quality image resizer",
    source = {
        url = "https://codeload.github.com/nothings/stb/tar.gz/4e9b368bfc071e97206ea5c6adba68dd0cbf8897",
        strip = 1,
    },
    dependencies = {  },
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

-- stb-image 4e9b368 -- atomic header component port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "stb--nothings/image",
    version = "4e9b368",
    license = "MIT OR Unlicense",
    homepage = "https://github.com/nothings/stb",
    description = "Single-header image decoder (PNG, JPEG, BMP, TGA, GIF, HDR)",
    source = {
        url = "https://codeload.github.com/nothings/stb/tar.gz/4e9b368bfc071e97206ea5c6adba68dd0cbf8897",
        strip = 1,
    },
    dependencies = {  },
    header = {
        headers = { { src = "stb_image.h" } },
        include = "stb_image.h",
        cxx = false,
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}

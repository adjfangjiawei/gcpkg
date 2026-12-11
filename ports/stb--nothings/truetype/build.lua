-- stb-truetype 4e9b368 -- atomic header component port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "stb--nothings/truetype",
    version = "4e9b368",
    license = "MIT OR Unlicense",
    homepage = "https://github.com/nothings/stb",
    description = "Single-header TrueType/OpenType font rasterizer",
    source = {
        url = "https://codeload.github.com/nothings/stb/tar.gz/4e9b368bfc071e97206ea5c6adba68dd0cbf8897",
        strip = 1,
    },
    dependencies = {  },
    header = {
        headers = { { src = "stb_truetype.h" } },
        include = "stb_truetype.h",
        cxx = false,
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}

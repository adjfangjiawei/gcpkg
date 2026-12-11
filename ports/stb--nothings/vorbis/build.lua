-- stb-vorbis 4e9b368 -- atomic header component port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "stb--nothings/vorbis",
    version = "4e9b368",
    license = "MIT OR Unlicense",
    homepage = "https://github.com/nothings/stb",
    description = "Single-file Ogg Vorbis audio decoder",
    source = {
        url = "https://codeload.github.com/nothings/stb/tar.gz/4e9b368bfc071e97206ea5c6adba68dd0cbf8897",
        strip = 1,
    },
    dependencies = {  },
    header = {
        headers = { { src = "stb_vorbis.c" } },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}

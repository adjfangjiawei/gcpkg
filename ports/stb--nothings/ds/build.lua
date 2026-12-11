-- stb-ds 4e9b368 -- atomic header component port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "stb--nothings/ds",
    version = "4e9b368",
    license = "MIT OR Unlicense",
    homepage = "https://github.com/nothings/stb",
    description = "Type-safe dynamic arrays and hash tables for C",
    source = {
        url = "https://codeload.github.com/nothings/stb/tar.gz/4e9b368bfc071e97206ea5c6adba68dd0cbf8897",
        strip = 1,
    },
    dependencies = {  },
    header = {
        headers = { { src = "stb_ds.h" } },
        include = "stb_ds.h",
        cxx = false,
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}

-- minimp3 master -- header-only C/C++ library port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "minimp3--lieff",
    version = "master",
    license = "CC0-1.0",
    homepage = "https://github.com/lieff/minimp3",
    description = "Minimalistic, fast, single-header MP3 decoder in C",
    source = {
        url = "https://codeload.github.com/lieff/minimp3/tar.gz/refs/heads/master",
        strip = 1,
    },
    dependencies = {  },
    header = {
        headers = { { src = "minimp3.h" }, { src = "minimp3_ex.h" } },
        include = "minimp3.h",
        cxx = false,
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}

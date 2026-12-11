-- qoi master -- header-only C/C++ library port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "qoi--phoboslab",
    version = "master",
    license = "MIT",
    homepage = "https://qoiformat.org",
    description = "The Quite OK Image Format for fast, lossless image compression",
    source = {
        url = "https://codeload.github.com/phoboslab/qoi/tar.gz/refs/heads/master",
        strip = 1,
    },
    dependencies = {  },
    header = {
        headers = { { src = "qoi.h" } },
        include = "qoi.h",
        cxx = false,
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}

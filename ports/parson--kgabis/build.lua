-- parson 1.5.3 -- header-only C/C++ library port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "parson--kgabis",
    version = "master",
    license = "MIT",
    homepage = "https://github.com/kgabis/parson",
    description = "Lightweight JSON library written in C",
    source = {
        url = "https://codeload.github.com/kgabis/parson/tar.gz/refs/heads/master",
        strip = 1,
    },
    dependencies = {  },
    header = {
        headers = { { src = "parson.h" }, { src = "parson.c" } },
        include = "parson.h",
        cxx = false,
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}

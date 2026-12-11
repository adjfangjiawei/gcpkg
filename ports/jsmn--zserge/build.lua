-- jsmn 1.1.0 -- header-only C/C++ library port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "jsmn--zserge",
    version = "1.1.0",
    license = "MIT",
    homepage = "https://github.com/zserge/jsmn",
    description = "World fastest minimalistic JSON parser in C (single header)",
    source = {
        url = "https://codeload.github.com/zserge/jsmn/tar.gz/refs/tags/v1.1.0",
        strip = 1,
    },
    dependencies = {  },
    header = {
        headers = { { src = "jsmn.h" } },
        include = "jsmn.h",
        cxx = false,
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}

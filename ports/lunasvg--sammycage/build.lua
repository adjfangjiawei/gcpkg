-- lunasvg 3.2.1 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "lunasvg--sammycage",
    version = "3.2.1",
    license = "MIT",
    homepage = "https://github.com/sammycage/lunasvg",
    description = "Standalone SVG rendering library in C++",
    source = {
        url = "https://codeload.github.com/sammycage/lunasvg/tar.gz/refs/tags/v3.2.1",
        strip = 1,
    },
    dependencies = { "plutovg--sammycage" },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "lunasvg" },
        binaries = {},
    },
}

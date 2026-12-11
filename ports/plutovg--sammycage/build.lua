-- plutovg 0.0.13 -- standalone 2D vector graphics library in C (atomic dependency of lunasvg).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "plutovg--sammycage",
    version = "0.0.13",
    license = "MIT",
    homepage = "https://github.com/sammycage/plutovg",
    description = "Tiny 2D vector graphics library in C",
    source = {
        url = "https://codeload.github.com/sammycage/plutovg/tar.gz/refs/tags/v0.0.13",
        strip = 1,
    },
    dependencies = {},
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/plutovg" },
        libdirs = { "@LIBDIR@" },
        libs = { "plutovg" },
        binaries = {},
    },
}

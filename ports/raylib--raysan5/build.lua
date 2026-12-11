-- raylib 5.5 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "raylib--raysan5",
    version = "5.5",
    license = "Zlib",
    homepage = "https://www.raylib.com",
    description = "Simple and easy-to-use library to enjoy videogames programming",
    source = {
        url = "https://codeload.github.com/raysan5/raylib/tar.gz/refs/tags/5.5",
        strip = 1,
    },
    dependencies = {},
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "raylib" },
        binaries = {},
    },
}

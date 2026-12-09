-- SDL2 2.32.2 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "sdl2",
    version = "2.32.2",
    license = "Zlib",
    homepage = "https://www.libsdl.org",
    description = "Simple DirectMedia Layer 2 cross-platform multimedia library",
    source = {
        url = "https://github.com/libsdl-org/SDL/releases/download/release-2.32.2/SDL2-2.32.2.tar.gz",
        strip = 1,
    },
    dependencies = {},
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/SDL2" },
        libdirs = { "@LIBDIR@" },
        libs = { "SDL2" },
        binaries = { "@PREFIX@/bin" },
    },
}

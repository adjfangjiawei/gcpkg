-- sdl2-ttf 2.24.0 -- atomic SDL2 companion library port.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "sdl2--libsdl-org/ttf",
    version = "2.24.0",
    license = "Zlib",
    homepage = "https://github.com/libsdl-org/SDL_ttf",
    description = "TrueType font rendering library for SDL2",
    source = {
        url = "https://codeload.github.com/libsdl-org/SDL_ttf/tar.gz/refs/tags/release-2.24.0",
        strip = 1,
    },
    dependencies = { "sdl2--libsdl-org", "freetype" },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/SDL2" },
        libdirs = { "@LIBDIR@" },
        libs = { "SDL2_ttf" },
    },
}

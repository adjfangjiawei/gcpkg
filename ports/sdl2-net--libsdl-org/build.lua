-- sdl2-net 2.2.0 -- atomic SDL2 companion library port.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "sdl2-net--libsdl-org",
    version = "2.2.0",
    license = "Zlib",
    homepage = "https://github.com/libsdl-org/SDL_net",
    description = "Portable TCP/UDP networking library for SDL2",
    source = {
        url = "https://codeload.github.com/libsdl-org/SDL_net/tar.gz/refs/tags/release-2.2.0",
        strip = 1,
    },
    dependencies = { "sdl2--libsdl-org" },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/SDL2" },
        libdirs = { "@LIBDIR@" },
        libs = { "SDL2_net" },
    },
}

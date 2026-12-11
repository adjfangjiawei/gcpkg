-- sdl2-mixer 2.8.1 -- atomic SDL2 companion library port.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "sdl2-mixer--libsdl-org",
    version = "2.8.1",
    license = "Zlib",
    homepage = "https://github.com/libsdl-org/SDL_mixer",
    description = "Multi-channel audio mixer library for SDL2",
    source = {
        url = "https://codeload.github.com/libsdl-org/SDL_mixer/tar.gz/refs/tags/release-2.8.1",
        strip = 1,
    },
    dependencies = { "sdl2--libsdl-org", "libogg--xiph", "libvorbis--xiph", "flac--xiph" },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/SDL2" },
        libdirs = { "@LIBDIR@" },
        libs = { "SDL2_mixer" },
    },
}

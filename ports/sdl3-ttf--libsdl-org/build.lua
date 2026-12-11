-- sdl3-ttf 3.2.2 -- atomic SDL3 add-on library (SDL_ttf).
local recipe = require("gcpkg.recipe")
return recipe.cmake {
    name = "sdl3-ttf--libsdl-org", version = "3.2.2", license = "Zlib",
    homepage = "https://github.com/libsdl-org/SDL_ttf",
    description = "SDL3 TrueType/OpenType font rendering library",
    source = { url = "https://codeload.github.com/libsdl-org/SDL_ttf/tar.gz/refs/tags/release-3.2.2", strip = 1 },
    dependencies = { "sdl3--libsdl-org", "freetype", "harfbuzz" },
    cmake = { generator = "Ninja", defines = {} },
    exports = { includes = { "@PREFIX@/include", "@PREFIX@/include/SDL3" }, libdirs = { "@LIBDIR@" }, libs = { "SDL3_ttf" }, binaries = {} },
}

-- sdl2-image 2.8.8 -- atomic SDL2 companion library port.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "sdl2--libsdl-org/image",
    version = "2.8.8",
    license = "Zlib",
    homepage = "https://github.com/libsdl-org/SDL_image",
    description = "Image loading library for SDL2 (PNG, JPEG, WebP, BMP, TGA, GIF)",
    source = {
        url = "https://codeload.github.com/libsdl-org/SDL_image/tar.gz/refs/tags/release-2.8.8",
        strip = 1,
    },
    dependencies = { "sdl2--libsdl-org", "libpng--pnggroup", "libjpeg-turbo", "libwebp--webmproject" },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/SDL2" },
        libdirs = { "@LIBDIR@" },
        libs = { "SDL2_image" },
    },
}

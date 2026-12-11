-- sdl3-image 3.2.4 -- atomic SDL3 add-on library (SDL_image).
local recipe = require("gcpkg.recipe")
return recipe.cmake {
    name = "sdl3--libsdl-org/image", version = "3.2.4", license = "Zlib",
    homepage = "https://github.com/libsdl-org/SDL_image",
    description = "SDL3 image loading library (PNG, JPEG, WebP, BMP, TGA)",
    source = { url = "https://codeload.github.com/libsdl-org/SDL_image/tar.gz/refs/tags/release-3.2.4", strip = 1 },
    dependencies = { "sdl3--libsdl-org", "libpng--pnggroup", "libjpeg-turbo", "libwebp--webmproject" },
    cmake = { generator = "Ninja", defines = {} },
    exports = { includes = { "@PREFIX@/include", "@PREFIX@/include/SDL3" }, libdirs = { "@LIBDIR@" }, libs = { "SDL3_image" }, binaries = {} },
}

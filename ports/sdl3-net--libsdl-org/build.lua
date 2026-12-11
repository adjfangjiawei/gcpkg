-- sdl3-net 3.0.0 -- atomic SDL3 add-on library (SDL_net).
local recipe = require("gcpkg.recipe")
return recipe.cmake {
    name = "sdl3-net--libsdl-org", version = "3.0.0", license = "Zlib",
    homepage = "https://github.com/libsdl-org/SDL_net",
    description = "SDL3 portable TCP/UDP networking library",
    source = { url = "https://codeload.github.com/libsdl-org/SDL_net/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "sdl3--libsdl-org" },
    cmake = { generator = "Ninja", defines = {} },
    exports = { includes = { "@PREFIX@/include", "@PREFIX@/include/SDL3" }, libdirs = { "@LIBDIR@" }, libs = { "SDL3_net" }, binaries = {} },
}

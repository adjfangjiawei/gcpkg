-- sdl3-ttf 3.2.2 -- atomic SDL3 add-on library (SDL_ttf).
local recipe = require("gcpkg.recipe")
return recipe.cmake {
    cmake = { generator = "Ninja", defines = {} },
    exports = { includes = { "@PREFIX@/include", "@PREFIX@/include/SDL3" }, libdirs = { "@LIBDIR@" }, libs = { "SDL3_ttf" }, binaries = {} },
}

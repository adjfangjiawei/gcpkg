-- sdl3-net 3.0.0 -- atomic SDL3 add-on library (SDL_net).
local recipe = require("gcpkg.recipe")
return recipe.cmake {
    cmake = { generator = "Ninja", defines = {} },
    exports = { includes = { "@PREFIX@/include", "@PREFIX@/include/SDL3" }, libdirs = { "@LIBDIR@" }, libs = { "SDL3_net" }, binaries = {} },
}

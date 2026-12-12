-- sdl3-image 3.2.4 -- atomic SDL3 add-on library (SDL_image).
local recipe = require("gcpkg.recipe")
return recipe.cmake {
    cmake = { generator = "Ninja", defines = {} },
    exports = { includes = { "@PREFIX@/include", "@PREFIX@/include/SDL3" }, libdirs = { "@LIBDIR@" }, libs = { "SDL3_image" }, binaries = {} },
}

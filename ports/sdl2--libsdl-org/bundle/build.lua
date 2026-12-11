-- sdl2-bundle 2.30.11 -- umbrella meta-port aggregating atomic component ports.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "sdl2--libsdl-org/bundle",
    version = "2.30.11",
    license = "Zlib",
    homepage = "https://www.libsdl.org",
    description = "Umbrella bundle for SDL2 + atomic SDL2_image, SDL2_ttf, SDL2_mixer, and SDL2_net components",
    dependencies = { "sdl2--libsdl-org" },
}

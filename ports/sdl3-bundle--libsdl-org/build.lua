-- sdl3-bundle -- umbrella meta-port composing sdl3 + sdl3-image + sdl3-ttf + sdl3-net.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "sdl3-bundle--libsdl-org", version = "3.2.0", license = "Zlib",
    homepage = "https://libsdl.org",
    description = "Modular SDL3 umbrella composing sdl3 core + sdl3-image, sdl3-ttf, and sdl3-net",
    dependencies = { "sdl3--libsdl-org" },
}

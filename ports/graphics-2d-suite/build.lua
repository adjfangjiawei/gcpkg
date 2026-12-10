-- graphics-2d-suite 1.0.0 -- umbrella meta-port aggregating atomic component ports.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "graphics-2d-suite",
    version = "1.0.0",
    license = "MIT",
    homepage = "https://freetype.org",
    description = "Modular umbrella bundle for 2D vector/text rendering (freetype, harfbuzz, cairo, lunasvg, thorvg, msdfgen, blend2d)",
    dependencies = {  },
}

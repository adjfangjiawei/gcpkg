-- recastnavigation 1.6.0 -- umbrella meta-port aggregating atomic component ports.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "recastnavigation",
    version = "1.6.0",
    license = "Zlib",
    homepage = "https://recastnav.com",
    description = "Umbrella bundle aggregating atomic Recast, Detour, DetourCrowd, DetourTileCache, and DebugUtils components",
    dependencies = {  },
}

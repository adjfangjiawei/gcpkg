-- skia-suite -- umbrella meta-port composing all atomic skia components.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "skia--google/suite", version = "main", license = "BSD-3-Clause",
    homepage = "https://skia.org",
    description = "Modular Skia 2D graphics umbrella composing 14 atomic Skia + skcms components",
    dependencies = { "skia--google/core" },
}

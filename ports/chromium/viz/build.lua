-- chromium-viz -- umbrella meta-port composing atomic chromium-viz-* Chromium components.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "chromium/viz", version = "main", license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium Viz display compositor service umbrella (4 atomic components)",
    dependencies = { "chromium/viz/common" },
}

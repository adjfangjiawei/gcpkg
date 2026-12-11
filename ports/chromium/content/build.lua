-- chromium-content -- umbrella meta-port composing atomic chromium-content-* Chromium components.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "chromium/content", version = "main", license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium Content multi-process web platform umbrella (8 atomic components)",
    dependencies = { "chromium/content/common" },
}

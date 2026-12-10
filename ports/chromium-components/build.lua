-- chromium-components -- umbrella meta-port composing atomic chromium-components-* Chromium components.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "chromium-components", version = "main", license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium shared browser components umbrella (56 atomic components)",
    dependencies = { "chromium-components-prefs" },
}

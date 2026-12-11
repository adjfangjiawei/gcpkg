-- chromium-ui -- umbrella meta-port composing atomic chromium-ui-* Chromium components.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "chromium/ui", version = "main", license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium UI/GFX/Events/Ozone/Views umbrella (16 atomic components)",
    dependencies = { "chromium/ui/gfx/geometry" },
}

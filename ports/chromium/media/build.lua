-- chromium-media -- umbrella meta-port composing atomic chromium-media-* Chromium components.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "chromium/media", version = "main", license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium media audio/video pipeline umbrella (11 atomic components)",
    dependencies = { "chromium/media/base" },
}

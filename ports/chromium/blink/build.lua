-- chromium-blink -- umbrella meta-port composing atomic chromium-blink-* Chromium components.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "chromium/blink", version = "main", license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium Blink web rendering engine umbrella (20 atomic components)",
    dependencies = { "chromium/blink/wtf" },
}

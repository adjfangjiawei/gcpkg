-- chromium-cc -- umbrella meta-port composing atomic chromium-cc-* Chromium components.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "chromium/cc", version = "main", license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium CC compositor umbrella (10 atomic components)",
    dependencies = { "chromium/cc/base" },
}

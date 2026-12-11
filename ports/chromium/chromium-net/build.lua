-- chromium-net -- umbrella meta-port composing atomic chromium-net-* Chromium components.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "chromium-net", version = "main", license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium net networking stack umbrella (15 atomic components)",
    dependencies = { "chromium-net-base" },
}

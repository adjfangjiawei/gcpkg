-- chromium-services -- umbrella meta-port composing atomic chromium-services-* Chromium components.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "chromium/services", version = "main", license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium Mojo microservices umbrella (16 atomic services)",
    dependencies = { "chromium/services/network" },
}

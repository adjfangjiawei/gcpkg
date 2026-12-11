-- chromium-mojo -- umbrella meta-port composing atomic chromium-mojo-* Chromium components.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "chromium/mojo", version = "main", license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium Mojo cross-process IPC umbrella (6 atomic components)",
    dependencies = { "chromium/mojo/core" },
}

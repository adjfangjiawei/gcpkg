-- chromium-gpu -- umbrella meta-port composing atomic chromium-gpu-* Chromium components.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "chromium-gpu", version = "main", license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium GPU command buffer & IPC umbrella (8 atomic components)",
    dependencies = { "chromium-gpu-config" },
}

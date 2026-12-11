-- chromium-core-primitives -- umbrella meta-port composing atomic chromium-core-primitives-* Chromium components.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "chromium-core-primitives", version = "main", license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium core foundational subsystems (url, crypto, ipc, sql, sandbox, storage)",
    dependencies = { "chromium-url" },
}

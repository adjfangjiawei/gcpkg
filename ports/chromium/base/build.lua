-- chromium-base -- umbrella meta-port composing atomic chromium-base-* Chromium components.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "chromium/base", version = "main", license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium base foundational C++ library umbrella (18 atomic sub-components)",
    dependencies = { "chromium/base/numerics" },
}

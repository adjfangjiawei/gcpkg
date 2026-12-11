-- onetbb 2022.0.0 -- umbrella composing atomic onetbb-suite components.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "onetbb--oneapi-src", version = "2022.0.0", license = "Apache-2.0",
    homepage = "https://oneapi-src.github.io/oneTBB/",
    description = "Modular oneTBB umbrella composing atomic tbb-core and tbb-malloc",
    dependencies = { "onetbb--oneapi-src/core", "onetbb--oneapi-src/malloc" },
}

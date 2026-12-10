-- abseil-modular 20240722.0 -- umbrella meta-port composing all 21 atomic Abseil modules.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "abseil-modular",
    version = "20240722.0",
    license = "Apache-2.0",
    homepage = "https://abseil.io",
    description = "Modular Abseil umbrella composing all 21 atomic absl-* component ports",
    dependencies = { "absl-base" },
}

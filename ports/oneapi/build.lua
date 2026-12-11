-- oneapi 2026.3 -- umbrella meta-port.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "oneapi",
    version = "2026.3",
    license = "Apache-2.0",
    homepage = "https://www.oneapi.io",
    description = "Intel oneAPI open-source performance libraries umbrella (oneTBB, oneDNN, oneDPL, oneMath)",
    dependencies = { "onetbb--oneapi-src", "oneapi/dnn", "oneapi/dpl", "oneapi/math" },
}

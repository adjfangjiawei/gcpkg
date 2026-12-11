-- cjson 1.7.18 -- zero-rebuild umbrella meta port composing cjson-core + optional cjson-utils.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "cjson--davegamble",
    version = "1.7.18",
    license = "MIT",
    homepage = "https://github.com/DaveGamble/cJSON",
    description = "Umbrella meta port composing atomic cjson-core + optional cjson-utils (zero rebuild)",
    dependencies = { "cjson--davegamble/core" },
}

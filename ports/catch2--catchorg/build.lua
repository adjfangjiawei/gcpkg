-- catch2 3.7.1 -- zero-rebuild umbrella meta port composing catch2-core + catch2-main.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "catch2--catchorg",
    version = "3.7.1",
    license = "BSL-1.0",
    homepage = "https://github.com/catchorg/Catch2",
    description = "Umbrella meta port composing atomic catch2-core + optional catch2-main (zero rebuild)",
    dependencies = { "catch2-core--catchorg" },
}

-- clipper2 1.5.2 -- zero-rebuild umbrella meta port composing clipper2-core + optional clipper2-z.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "clipper2--angusjohnson",
    version = "1.5.2",
    license = "BSL-1.0",
    homepage = "https://github.com/AngusJohnson/Clipper2",
    description = "Umbrella meta port composing atomic clipper2-core (2D) + optional clipper2-z (2.5D)",
    dependencies = { "clipper2--angusjohnson/core" },
}

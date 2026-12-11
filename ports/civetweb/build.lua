-- civetweb v1.16 -- zero-rebuild umbrella meta port composing civetweb-c + optional civetweb-cpp.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "civetweb",
    version = "v1.16",
    license = "MIT",
    homepage = "https://github.com/civetweb/civetweb",
    description = "Umbrella meta port composing atomic civetweb-c + optional civetweb-cpp (zero rebuild)",
    dependencies = { "civetweb-c--civetweb" },
}

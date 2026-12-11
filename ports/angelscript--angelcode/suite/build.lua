-- angelscript-suite 2.37.0 -- zero-rebuild umbrella composing angelscript core + atomic add-ons.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "angelscript--angelcode/suite",
    version = "2.37.0",
    license = "Zlib",
    homepage = "https://www.angelcode.com/angelscript/",
    description = "Umbrella meta port composing AngelScript VM + official atomic add-ons (zero rebuild)",
    dependencies = { "angelscript--angelcode" },
}

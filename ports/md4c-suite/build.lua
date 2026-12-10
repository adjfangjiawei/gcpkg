-- md4c-suite 0.5.2 -- umbrella composing md4c-core and md4c-html.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "md4c-suite", version = "0.5.2", license = "MIT",
    homepage = "https://github.com/mity/md4c",
    description = "Modular MD4C umbrella composing atomic md4c-core and md4c-html",
    dependencies = { "md4c-core", "md4c-html" },
}

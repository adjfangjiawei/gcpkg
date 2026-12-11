-- md4c 0.5.2 -- zero-conflict umbrella composing atomic md4c-core and md4c-html.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "md4c--mity",
    version = "0.5.2",
    license = "MIT",
    homepage = "https://github.com/mity/md4c",
    description = "CommonMark Markdown parser umbrella composing atomic md4c-core and md4c-html",
    dependencies = { "md4c-core--mity", "md4c-html--mity" },
}

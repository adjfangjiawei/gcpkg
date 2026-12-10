-- msdfgen-suite 1.12.1 -- umbrella composing msdfgen-core and msdfgen-ext.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "msdfgen-suite", version = "1.12.1", license = "MIT",
    homepage = "https://github.com/Chlumsky/msdfgen",
    description = "Modular msdfgen umbrella composing atomic msdfgen-core and msdfgen-ext",
    dependencies = { "msdfgen-core", "msdfgen-ext" },
}

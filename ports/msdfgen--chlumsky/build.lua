-- msdfgen 1.12.1 -- zero-conflict umbrella composing atomic msdfgen-core and msdfgen-ext.
local recipe = require("gcpkg.recipe")
return recipe.meta {
    name = "msdfgen--chlumsky",
    version = "1.12.1",
    license = "MIT",
    homepage = "https://github.com/Chlumsky/msdfgen",
    description = "Multi-channel signed distance field umbrella composing atomic msdfgen-core and msdfgen-ext",
    dependencies = { "msdfgen-core--chlumsky", "msdfgen-ext--chlumsky" },
}

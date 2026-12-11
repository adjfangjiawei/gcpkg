-- scripting-suite 1.0.0 -- umbrella meta-port aggregating atomic component ports.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "suites/scripting",
    version = "1.0.0",
    license = "MIT",
    homepage = "https://www.lua.org",
    description = "Modular umbrella bundle for embeddable scripting engines (lua, luajit, quickjs, duktape, pocketpy, angelscript, sol2)",
    dependencies = {  },
}

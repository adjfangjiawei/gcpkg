-- json-suite 1.0.0 -- umbrella meta-port aggregating atomic component ports.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "suites/json",
    version = "1.0.0",
    license = "MIT",
    homepage = "https://json.org",
    description = "Modular umbrella bundle for C/C++ JSON libraries (nlohmann-json, yyjson, simdjson, rapidjson, cjson, json-c, jsmn, parson)",
    dependencies = {  },
}

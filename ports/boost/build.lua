-- boost 1.87.0 -- umbrella meta-port composing 57 official boostorg/* atomic ports.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "boost",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/",
    description = "Modular Boost umbrella composing official standalone boostorg/* atomic ports (57 components)",
    dependencies = {
        "boost-config", "boost-predef", "boost-mp11", "boost-preprocessor",
        "boost-leaf", "boost-pfr", "boost-assert", "boost-static-assert",
        "boost-throw-exception", "boost-core", "boost-describe",
        "boost-container-hash", "boost-variant2", "boost-endian",
        "boost-align", "boost-smart-ptr", "boost-intrusive", "boost-scope",
        "boost-system", "boost-regex",
    },
}

-- boost 1.87.0 -- umbrella meta-port composing 57 official boostorg/* atomic ports.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "boost--boostorg",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/",
    description = "Modular Boost umbrella composing official standalone boostorg/* atomic ports (57 components)",
    dependencies = {
        "boost--boostorg/config", "boost--boostorg/predef", "boost--boostorg/mp11", "boost--boostorg/preprocessor",
        "boost--boostorg/leaf", "boost--boostorg/pfr", "boost--boostorg/assert", "boost--boostorg/static-assert",
        "boost--boostorg/throw-exception", "boost--boostorg/core", "boost--boostorg/describe",
        "boost--boostorg/container-hash", "boost--boostorg/variant2", "boost--boostorg/endian",
        "boost--boostorg/align", "boost--boostorg/smart-ptr", "boost--boostorg/intrusive", "boost--boostorg/scope",
        "boost--boostorg/system", "boost--boostorg/regex",
    },
}

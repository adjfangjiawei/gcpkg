-- msgpack 6.1.0 -- umbrella alias composing atomic msgpack-c (deduplicated from legacy 6.0.1).
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "msgpack",
    version = "6.1.0",
    license = "BSL-1.0",
    homepage = "https://github.com/msgpack/msgpack-c",
    description = "MessagePack serialization umbrella alias (composes atomic msgpack-c)",
    dependencies = { "msgpack-c--msgpack" },
    exports = {
        includes = {},
        libdirs = {},
        libs = {},
        binaries = {},
    },
}

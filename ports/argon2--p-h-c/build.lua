-- argon2 20190702 -- zero-rebuild umbrella meta port composing libargon2 + argon2-cli.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "argon2--p-h-c",
    version = "20190702",
    license = "CC0-1.0 OR Apache-2.0",
    homepage = "https://github.com/P-H-C/phc-winner-argon2",
    description = "Umbrella meta port composing atomic libargon2 library + argon2-cli utility (zero rebuild)",
    dependencies = { "argon2--p-h-c/lib" },
}

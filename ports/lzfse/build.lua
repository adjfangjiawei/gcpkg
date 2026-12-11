-- lzfse 1.0 -- umbrella meta-port composing atomic liblzfse + lzfse-cli.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "lzfse",
    version = "1.0",
    license = "BSD-3-Clause",
    homepage = "https://github.com/lzfse/lzfse",
    description = "Apple LZFSE compression umbrella meta-port (liblzfse + lzfse-cli)",
    dependencies = { "lzfse/lib", "lzfse/cli" },
    exports = { includes = {}, libdirs = {}, libs = {}, binaries = {} },
}

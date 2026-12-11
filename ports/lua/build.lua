-- lua 5.4.7 -- umbrella meta-port composing atomic liblua + lua-cli.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "lua",
    version = "5.4.7",
    description = "Lua 5.4 umbrella meta-port (liblua + lua-cli)",
    license = "MIT",
    homepage = "https://www.lua.org",
    dependencies = { "lua/liblua", "lua/cli" },
    exports = { includes = {}, libdirs = {}, libs = {}, binaries = {} },
}

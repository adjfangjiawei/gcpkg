-- lmdb 0.9.31 -- umbrella meta-port composing atomic liblmdb + lmdb-tools.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "lmdb",
    version = "0.9.31",
    license = "OLDAP-2.8",
    homepage = "https://github.com/LMDB/lmdb",
    description = "Memory-mapped transactional key/value store (umbrella: liblmdb + lmdb-tools)",
    dependencies = { "liblmdb--lmdb", "lmdb-tools--lmdb" },
    exports = { includes = {}, libdirs = {}, libs = {}, binaries = {} },
}

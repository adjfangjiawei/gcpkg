-- lmdb++ 1.0.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "lmdbxx--hoytech",
    version = "1.0.0",
    license = "Unlicense",
    homepage = "https://github.com/hoytech/lmdbxx",
    description = "Modern C++17 wrapper for the LMDB embedded B+ tree database",
    source = {
        url = "https://codeload.github.com/hoytech/lmdbxx/tar.gz/refs/tags/1.0.0",
        strip = 1,
    },
    dependencies = { "lmdb" },
    headers = { { src = "lmdb++.h", dst = "include/lmdb++.h" } },
    exports = { includes = { "@PREFIX@/include" }, libdirs = {}, libs = {}, binaries = {} },
}

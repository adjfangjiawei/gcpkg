-- RocksDB 9.10.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "rocksdb--facebook",
    version = "9.10.0",
    license = "GPL-2.0 OR Apache-2.0",
    homepage = "https://rocksdb.org",
    description = "Embeddable persistent key-value store for fast storage",
    source = {
        url = "https://codeload.github.com/facebook/rocksdb/tar.gz/refs/tags/v9.10.0",
        strip = 1,
    },
    dependencies = { "zlib--madler", "zstd--facebook", "lz4", "snappy--google" },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "rocksdb" },
        binaries = {},
    },
}

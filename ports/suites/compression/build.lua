-- compression-suite 1.0.0 -- umbrella meta-port aggregating atomic component ports.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "suites/compression",
    version = "1.0.0",
    license = "Zlib",
    homepage = "https://zlib.net",
    description = "Modular umbrella bundle for C/C++ compression codecs (zlib, bzip2, xz, lz4, zstd, brotli, snappy, lzo, libdeflate, miniz)",
    dependencies = {  },
}

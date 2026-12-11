-- crc32c 1.1.2 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "crc32c--google",
    version = "1.1.2",
    license = "BSD-3-Clause",
    homepage = "https://github.com/google/crc32c",
    description = "CRC32C implementation with support for CPU-specific acceleration instructions",
    source = {
        url = "https://codeload.github.com/google/crc32c/tar.gz/refs/tags/1.1.2",
        strip = 1,
    },
    dependencies = {  },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "crc32c" },
        binaries = {},
    },
}

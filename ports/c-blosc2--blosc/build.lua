-- c-blosc2 2.17.1 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "c-blosc2--blosc",
    version = "2.17.1",
    license = "BSD-3-Clause",
    homepage = "https://www.blosc.org",
    description = "High-performance next-generation binary compression library for structured data",
    source = {
        url = "https://codeload.github.com/Blosc/c-blosc2/tar.gz/refs/tags/v2.17.1",
        strip = 1,
    },
    dependencies = { "zlib--madler", "zstd--facebook", "lz4" },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "blosc2" },
        link_flags = { "-lpthread", "-lm" },
        binaries = {},
    },
}

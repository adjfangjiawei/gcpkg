-- nanopb 0.4.9.1 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "nanopb",
    version = "0.4.9.1",
    license = "Zlib",
    homepage = "https://jpa.kapsi.fi/nanopb/",
    description = "Protocol Buffers with small code size for embedded C systems",
    source = {
        url = "https://codeload.github.com/nanopb/nanopb/tar.gz/refs/tags/0.4.9.1",
        strip = 1,
    },
    dependencies = {  },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/nanopb" },
        libdirs = { "@LIBDIR@" },
        libs = { "protobuf-nanopb" },
        binaries = {},
    },
}

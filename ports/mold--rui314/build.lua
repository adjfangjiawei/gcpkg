-- mold 2.37.1 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "mold--rui314",
    version = "2.37.1",
    license = "MIT",
    homepage = "https://github.com/rui314/mold",
    description = "A modern, ultra-fast ELF linker (drop-in replacement for ld/lld)",
    source = {
        url = "https://codeload.github.com/rui314/mold/tar.gz/refs/tags/v2.37.1",
        strip = 1,
    },
    dependencies = { "zlib--madler", "zstd--facebook" },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {  },
        binaries = {},
    },
}

-- Assimp 5.4.3 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "assimp",
    version = "5.4.3",
    license = "BSD-3-Clause",
    homepage = "https://www.assimp.org",
    description = "Open Asset Import Library for 3D model formats",
    source = {
        url = "https://codeload.github.com/assimp/assimp/tar.gz/refs/tags/v5.4.3",
        strip = 1,
    },
    dependencies = { "zlib--madler" },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "assimp" },
        binaries = {},
    },
}

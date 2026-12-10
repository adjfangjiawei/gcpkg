-- pocketpy 2.2.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "pocketpy",
    version = "2.2.0",
    license = "MIT",
    homepage = "https://pocketpy.dev",
    description = "Portable Python 3.x interpreter in C11 designed for game scripting and embedding",
    source = {
        url = "https://codeload.github.com/pocketpy/pocketpy/tar.gz/refs/tags/v2.2.0",
        strip = 1,
    },
    dependencies = {  },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "pocketpy" },
        binaries = {},
    },
}

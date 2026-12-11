-- fc--bytemaster 0.0.2024-6ac0085 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "fc--bytemaster",
    version = "0.0.2024-6ac0085",
    license = "MIT",
    homepage = "https://github.com/bytemaster/fc",
    description = "Fast Compiling C++ utility, crypto, reflection, and async library (bytemaster/fc)",

    source = {
        url = "https://codeload.github.com/bytemaster/fc/tar.gz/6ac0085e4046",
        strip = 1,
    },
    dependencies = { "boost--boostorg", "openssl", "zlib--madler" },
    cmake = {
        defines = {
            BUILD_SHARED_LIBS = "OFF",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "fc" },
        link_flags = { "-lpthread" },
    },
}

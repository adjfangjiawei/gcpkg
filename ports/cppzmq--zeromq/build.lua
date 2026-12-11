-- cppzmq 4.10.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "cppzmq--zeromq",
    version = "4.10.0",
    license = "MIT",
    homepage = "https://github.com/zeromq/cppzmq",
    description = "Header-only C++ binding for libzmq",
    source = {
        url = "https://codeload.github.com/zeromq/cppzmq/tar.gz/refs/tags/v4.10.0",
        strip = 1,
    },
    dependencies = { "libzmq--zeromq" },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {},
        binaries = {},
    },
}

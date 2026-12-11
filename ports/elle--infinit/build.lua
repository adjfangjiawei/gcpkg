-- elle--infinit 0.2.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "elle--infinit",
    version = "0.2.0",
    license = "LGPL-3.0-only",
    homepage = "https://github.com/infinit/elle",
    description = "Elle coroutine-based asynchronous C++ development framework",

    source = {
        url = "https://codeload.github.com/infinit/elle/tar.gz/refs/tags/0.2.0",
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
        libs = { "elle" },
        link_flags = { "-lpthread" },
    },
}

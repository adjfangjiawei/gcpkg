-- msgpack-c 6.1.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "msgpack-c--msgpack",
    version = "6.1.0",
    license = "BSL-1.0",
    homepage = "https://msgpack.org",
    description = "MessagePack efficient binary serialization library for C",
    source = {
        url = "https://github.com/msgpack/msgpack-c/releases/download/c-6.1.0/msgpack-c-6.1.0.tar.gz",
        strip = 1,
    },
    dependencies = {},
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "msgpack-c" },
        binaries = {},
    },
}

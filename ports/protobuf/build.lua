-- Protocol Buffers (protobuf) 29.3 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "protobuf",
    version = "29.3",
    license = "BSD-3-Clause",
    homepage = "https://protobuf.dev",
    description = "Google's language-neutral extensible structured data serialization mechanism",
    source = {
        url = "https://github.com/protocolbuffers/protobuf/releases/download/v29.3/protobuf-29.3.tar.gz",
        strip = 1,
    },
    dependencies = { "abseil", "zlib" },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "protobuf", "protobuf-lite" },
        binaries = { "@PREFIX@/bin" },
    },
}

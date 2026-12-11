-- xapiand--kronuz 0.40.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "xapiand--kronuz",
    version = "0.40.0",
    license = "MIT",
    homepage = "https://github.com/Kronuz/Xapiand",
    description = "Modern highly available distributed RESTful search and storage engine in C++",

    source = {
        url = "https://codeload.github.com/Kronuz/Xapiand/tar.gz/refs/tags/v0.40.0",
        strip = 1,
    },
    dependencies = { "zlib--madler", "lz4", "zstd--facebook", "openssl" },
    cmake = {
        defines = {
            BUILD_TESTING = "OFF",
            BUILD_SHARED_LIBS = "OFF",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {},
        binaries = { "@PREFIX@/bin" },
        link_flags = { "-lpthread", "-ldl" },
    },
}

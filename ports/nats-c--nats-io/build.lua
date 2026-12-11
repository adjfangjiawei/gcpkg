-- nats-c 3.9.2 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "nats-c--nats-io",
    version = "3.9.2",
    license = "Apache-2.0",
    homepage = "https://nats.io",
    description = "Official C client library for NATS messaging system",
    source = {
        url = "https://codeload.github.com/nats-io/nats.c/tar.gz/refs/tags/v3.9.2",
        strip = 1,
    },
    dependencies = { "openssl" },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "nats" },
        binaries = {},
    },
}

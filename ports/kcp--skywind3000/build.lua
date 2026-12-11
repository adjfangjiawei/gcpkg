-- kcp 1.7 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "kcp--skywind3000",
    version = "1.7",
    license = "MIT",
    homepage = "https://github.com/skywind3000/kcp",
    description = "Fast and reliable ARQ protocol for low-latency UDP transport",
    source = {
        url = "https://codeload.github.com/skywind3000/kcp/tar.gz/refs/tags/1.7",
        strip = 1,
    },
    dependencies = {  },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "kcp" },
        binaries = {},
    },
}

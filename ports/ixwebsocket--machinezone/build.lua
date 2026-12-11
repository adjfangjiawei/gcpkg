-- IXWebSocket 11.4.5 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "ixwebsocket--machinezone",
    version = "11.4.5",
    license = "BSD-3-Clause",
    homepage = "https://machinezone.github.io/IXWebSocket/",
    description = "C++ library for WebSocket client and server and HTTP client",
    source = {
        url = "https://codeload.github.com/machinezone/IXWebSocket/tar.gz/refs/tags/v11.4.5",
        strip = 1,
    },
    dependencies = { "zlib--madler" },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "ixwebsocket" },
        binaries = {},
    },
}

-- uwebsockets 20.71.0 -- header-only C/C++ library port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "uwebsockets--unetworking",
    version = "20.71.0",
    license = "Apache-2.0",
    homepage = "https://github.com/uNetworking/uWebSockets",
    description = "Simple, secure, and standards-compliant high-performance C++ HTTP/WebSocket library",
    source = {
        url = "https://codeload.github.com/uNetworking/uWebSockets/tar.gz/refs/tags/v20.71.0",
        strip = 1,
    },
    dependencies = { "zlib--madler" },
    header = {
        headers = { { src = "src", dst = "uWebSockets" } },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}

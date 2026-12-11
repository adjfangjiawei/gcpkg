-- Crow 1.2.1.2 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "crow--crowcpp",
    version = "1.2.1.2",
    license = "BSD-3-Clause",
    homepage = "https://crowcpp.org",
    description = "Fast and easy-to-use C++ microframework for HTTP and WebSockets",
    source = {
        url = "https://codeload.github.com/CrowCpp/Crow/tar.gz/refs/tags/v1.2.1.2",
        strip = 1,
    },
    dependencies = { "asio--chriskohlhoff" },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {},
        binaries = {},
    },
}

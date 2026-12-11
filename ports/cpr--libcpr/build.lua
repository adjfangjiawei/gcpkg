-- C++ Requests (cpr) 1.11.2 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "cpr--libcpr",
    version = "1.11.2",
    license = "MIT",
    homepage = "https://docs.libcpr.org",
    description = "C++ Requests: Curl for People, a spiritual port of Python Requests",
    source = {
        url = "https://codeload.github.com/libcpr/cpr/tar.gz/refs/tags/1.11.2",
        strip = 1,
    },
    dependencies = { "curl" },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "cpr" },
        binaries = {},
    },
}

-- llhttp 9.2.1 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "llhttp--nodejs",
    version = "9.2.1",
    license = "MIT",
    homepage = "https://llhttp.org",
    description = "Node.js HTTP/1.x parser library in C",
    source = {
        url = "https://codeload.github.com/nodejs/llhttp/tar.gz/refs/tags/release/v9.2.1",
        strip = 1,
    },
    dependencies = {  },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "llhttp" },
        binaries = {},
    },
}

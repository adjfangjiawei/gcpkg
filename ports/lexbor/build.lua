-- lexbor 2.4.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "lexbor",
    version = "2.4.0",
    license = "Apache-2.0",
    homepage = "https://lexbor.com",
    description = "Fast, zero-dependency HTML5, CSS, URL, and DOM browser engine C library",
    source = {
        url = "https://codeload.github.com/lexbor/lexbor/tar.gz/refs/tags/v2.4.0",
        strip = 1,
    },
    dependencies = {  },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "lexbor" },
        binaries = {},
    },
}

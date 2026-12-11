-- replxx 0.0.4 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "replxx--amokhuginnsson",
    version = "0.0.4",
    license = "BSD-3-Clause",
    homepage = "https://github.com/AmokHuginnsson/replxx",
    description = "Readline and libedit replacement supporting UTF-8, syntax highlighting, hints, and Windows",
    source = {
        url = "https://codeload.github.com/AmokHuginnsson/replxx/tar.gz/refs/tags/release-0.0.4",
        strip = 1,
    },
    dependencies = {  },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "replxx" },
        binaries = {},
    },
}

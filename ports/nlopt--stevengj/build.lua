-- nlopt 2.10.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "nlopt--stevengj",
    version = "2.10.0",
    license = "LGPL-2.1",
    homepage = "https://nlopt.readthedocs.io",
    description = "Free/open-source library for nonlinear optimization",
    source = {
        url = "https://codeload.github.com/stevengj/nlopt/tar.gz/refs/tags/v2.10.0",
        strip = 1,
    },
    dependencies = {  },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "nlopt" },
        binaries = {},
    },
}

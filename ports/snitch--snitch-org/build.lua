-- snitch 1.3.1 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "snitch--snitch-org",
    version = "1.3.1",
    license = "BSL-1.0",
    homepage = "https://github.com/snitch-org/snitch",
    description = "Lightweight C++20 testing framework",
    source = {
        url = "https://codeload.github.com/snitch-org/snitch/tar.gz/refs/tags/v1.3.1",
        strip = 1,
    },
    dependencies = {  },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "snitch" },
        binaries = {},
    },
}

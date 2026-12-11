-- xtl 0.7.7 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "xtl--xtensor-stack",
    version = "0.7.7",
    license = "BSD-3-Clause",
    homepage = "https://github.com/xtensor-stack/xtl",
    description = "Basic tools (containers, algorithms) used by xtensor and QuantStack C++ libraries",
    source = {
        url = "https://codeload.github.com/xtensor-stack/xtl/tar.gz/refs/tags/0.7.7",
        strip = 1,
    },
    dependencies = {  },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {  },
        binaries = {},
    },
}

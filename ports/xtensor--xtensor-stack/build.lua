-- xtensor 0.25.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "xtensor--xtensor-stack",
    version = "0.25.0",
    license = "BSD-3-Clause",
    homepage = "https://xtensor.readthedocs.io",
    description = "C++ tensors with broadcasting and lazy computing (NumPy-like C++ library)",
    source = {
        url = "https://codeload.github.com/xtensor-stack/xtensor/tar.gz/refs/tags/0.25.0",
        strip = 1,
    },
    dependencies = { "xtl--xtensor-stack" },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {  },
        binaries = {},
    },
}

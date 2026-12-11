-- nanobind 2.5.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "nanobind--wjakob",
    version = "2.5.0",
    license = "BSD-3-Clause",
    homepage = "https://nanobind.readthedocs.io",
    description = "Tiny and efficient C++/Python binding library (successor to pybind11)",
    source = {
        url = "https://codeload.github.com/wjakob/nanobind/tar.gz/refs/tags/v2.5.0",
        strip = 1,
    },
    dependencies = { "robin-map--tessil" },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/nanobind/include" },
        libdirs = { "@LIBDIR@" },
        libs = {  },
        binaries = {},
    },
}

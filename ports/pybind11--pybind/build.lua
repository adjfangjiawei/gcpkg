-- pybind11 2.13.6 -- gcpkg port definition.
-- Header-only C++/Python bindings; uses the python tool port.

local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        defines = {},
        args = {},
    },
    exports = {
      includes = {
        "@PREFIX@/include",
      },
      libdirs = {
        "@LIBDIR@",
      },
      libs = {},
      binaries = {
        "@PREFIX@/bin",
      },
    },
}

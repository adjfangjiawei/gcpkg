-- tinyxml2 10.0.0 -- gcpkg port definition.
-- Small C++ XML parser; tests off.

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
      libs = {
        "tinyxml2",
      },
      binaries = {},
    },
}

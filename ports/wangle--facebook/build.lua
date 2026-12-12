-- wangle 2026.10.26.00 -- gcpkg port definition.
-- Depends on folly + fizz from the same release line.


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
        "wangle",
      },
      binaries = {},
    },
}

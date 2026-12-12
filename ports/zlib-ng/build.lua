-- zlib-ng 2.2.4 -- gcpkg port definition.
-- zlib-ng in zlib-compat mode; all three test switches must be OFF.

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
        "z",
      },
      binaries = {},
    },
}

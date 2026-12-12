-- libsecp256k1 0.6.0 -- gcpkg port definition.
-- Optimised secp256k1 elliptic-curve library.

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
        "secp256k1",
      },
      binaries = {},
    },
}

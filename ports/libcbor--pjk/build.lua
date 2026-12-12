-- libcbor 0.11.0 -- gcpkg port definition.
-- CBOR serialization; tests disabled.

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
        "cbor",
      },
      binaries = {},
    },
}

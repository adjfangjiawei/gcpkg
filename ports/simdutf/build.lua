-- simdutf 5.6.3 -- gcpkg port definition.
-- SIMD Unicode validation/transcoding.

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
        "simdutf",
      },
      binaries = {},
    },
}

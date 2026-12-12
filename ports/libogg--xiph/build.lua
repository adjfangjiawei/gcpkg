-- libogg 1.3.5 -- gcpkg port definition.
-- Ogg container; bottom of the audio chain.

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
        "ogg",
      },
      binaries = {},
    },
}

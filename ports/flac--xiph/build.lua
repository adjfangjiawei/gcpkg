-- flac 1.4.3 -- gcpkg port definition.
-- FLAC codec on libogg.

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
        "FLAC",
      },
      link_flags = {
        "-lm",
      },
      binaries = {},
    },
}

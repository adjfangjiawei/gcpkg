-- c-blosc 1.21.6 -- gcpkg port definition.
-- Blosc blocking compressor; uses bundled codecs to stay self-contained.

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
        "blosc",
      },
      binaries = {},
    },
}

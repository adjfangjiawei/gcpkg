-- libsndfile 1.2.2 -- gcpkg port definition.
-- Widest new chain: libogg + libvorbis + opus + flac -> libsndfile.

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
        "sndfile",
      },
      binaries = {},
    },
}

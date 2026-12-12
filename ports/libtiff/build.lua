-- libtiff 4.7.0 -- gcpkg port definition.
-- TIFF on zlib + xz + zstd + libjpeg-turbo (existing and new ports).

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
        "tiff",
      },
      binaries = {},
    },
}

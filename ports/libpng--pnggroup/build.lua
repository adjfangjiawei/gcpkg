-- libpng 1.6.59 -- gcpkg port definition.
-- PNG library on the existing zlib port; headers also under include/libpng16.

local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        defines = {},
        args = {},
    },
    exports = {
      includes = {
        "@PREFIX@/include",
        "@PREFIX@/include/libpng16",
      },
      libdirs = {
        "@LIBDIR@",
      },
      libs = {
        "png16",
      },
      binaries = {},
    },
}

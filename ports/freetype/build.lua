-- freetype 2.13.3 -- gcpkg port definition.
-- Font renderer on zlib, bzip2, libpng and brotli (all existing ports).

local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        defines = function(ctx)
          local enabled = ctx.features.enabled
          return {
            FT_DISABLE_ZLIB = enabled.zlib and "OFF" or "ON",
            FT_DISABLE_BZIP2 = enabled.bzip2 and "OFF" or "ON",
            FT_DISABLE_PNG = enabled.png and "OFF" or "ON",
            FT_DISABLE_BROTLI = enabled.brotli and "OFF" or "ON",
          }
        end,
        args = {},
    },
    exports = {
      includes = {
        "@PREFIX@/include",
        "@PREFIX@/include/freetype2",
      },
      libdirs = {
        "@LIBDIR@",
      },
      libs = {
        "freetype",
      },
      binaries = {},
    },
}

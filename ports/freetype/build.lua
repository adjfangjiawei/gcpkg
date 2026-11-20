-- freetype 2.13.3 -- gcpkg port definition.
-- Font renderer on zlib, bzip2, libpng and brotli (all existing ports).

local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "freetype",
    version = "2.13.3",
    license = "FTL/GPL-2.0",
    homepage = "https://freetype.org",
    description = "FreeType font rendering engine",
    source = {
        url = "https://download.savannah.gnu.org/releases/freetype/freetype-2.13.3.tar.xz",
        sha256 = "0550350666d427c74daeb85d5ac7bb353acba5f76956395995311a9c6f063289",
        strip = 1,
    },
    dependencies = {},
    cmake = {
        defines = function(ctx)
          local enabled = ctx.features.enabled
          return {
          BUILD_TESTING = "OFF",
          FT_DISABLE_ZLIB = enabled.zlib and "OFF" or "ON",
          FT_DISABLE_BZIP2 = enabled.bzip2 and "OFF" or "ON",
          FT_DISABLE_PNG = enabled.png and "OFF" or "ON",
          FT_DISABLE_BROTLI = enabled.brotli and "OFF" or "ON",
          FT_DISABLE_HARFBUZZ = "ON",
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

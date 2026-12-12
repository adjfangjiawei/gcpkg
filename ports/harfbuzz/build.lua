-- harfbuzz 15.1.0 -- gcpkg port definition.
-- Text shaping engine; static Meson build on source-built freetype + glib, no system utilities.

local recipe = require("gcpkg.recipe")

return recipe.meson {
    meson = {
        options = {},
        args = {},
    },
    exports = {
      includes = {
        "@PREFIX@/include",
        "@PREFIX@/include/harfbuzz",
      },
      libdirs = {
        "@LIBDIR@",
      },
      libs = {
        "harfbuzz",
      },
      binaries = {},
    },
}

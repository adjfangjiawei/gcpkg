-- fribidi 1.0.15 -- gcpkg port definition.
-- Unicode bidi algorithm; Meson only (no configure in tag).

local recipe = require("gcpkg.recipe")

return recipe.meson {
    meson = {
        options = {},
        args = {},
    },
    exports = {
      includes = {
        "@PREFIX@/include",
        "@PREFIX@/include/fribidi",
      },
      libdirs = {
        "@LIBDIR@",
      },
      libs = {
        "fribidi",
      },
      binaries = {},
    },
}

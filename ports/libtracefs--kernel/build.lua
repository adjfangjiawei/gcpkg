-- libtracefs 1.8.2 -- gcpkg port definition.
-- tracefs wrapper; Meson, depends on libtraceevent, docs disabled.

local recipe = require("gcpkg.recipe")

return recipe.meson {
    meson = {
        options = {},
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
        "tracefs",
      },
      binaries = {},
    },
}

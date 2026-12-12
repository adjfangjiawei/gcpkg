-- Low-level pixel manipulation library (Cairo/X.org)
-- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.meson {
    meson = {
        options = {},
        auto_features = "disabled",
    },
    exports = {
      includes = { "@PREFIX@/include/pixman-1", "@PREFIX@/include" },
      libdirs = { "@LIBDIR@" },
      libs = { "pixman-1" }
    },
}

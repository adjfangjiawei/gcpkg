-- X.Org X server (Xorg / Xvfb / Xephyr)
-- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.meson {
    meson = {
        options = {},
        auto_features = "disabled",
    },
    exports = {
      includes = { "@PREFIX@/include/xorg", "@PREFIX@/include" },
      libdirs = { "@LIBDIR@" },
      binaries = { "@PREFIX@/bin" }
    },
}

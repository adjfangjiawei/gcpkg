-- Linux evdev input event wrapper library
-- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.meson {
    meson = {
        options = {},
        auto_features = "disabled",
    },
    exports = {
      includes = { "@PREFIX@/include/libevdev-1.0", "@PREFIX@/include" },
      libdirs = { "@LIBDIR@" },
      libs = { "evdev" }
    },
}

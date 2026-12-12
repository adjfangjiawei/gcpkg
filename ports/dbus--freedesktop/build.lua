-- D-Bus message bus library
-- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.meson {
    meson = {
        options = {},
        auto_features = "disabled",
    },
    exports = {
      includes = { "@PREFIX@/include/dbus-1.0", "@LIBDIR@/dbus-1.0/include" },
      libdirs = { "@LIBDIR@" },
      libs = { "dbus-1" },
      binaries = { "@PREFIX@/bin" }
    },
}

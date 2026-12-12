-- Generic PCI access library (X.org)
-- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.meson {
    meson = {
        options = {},
        auto_features = "disabled",
    },
    exports = {
      includes = { "@PREFIX@/include" },
      libdirs = { "@LIBDIR@" },
      libs = { "pciaccess" }
    },
}

-- Direct Rendering Manager user-space library
-- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.meson {
    meson = {
        options = {},
        auto_features = "disabled",
    },
    exports = {
      includes = { "@PREFIX@/include/libdrm", "@PREFIX@/include" },
      libdirs = { "@LIBDIR@" },
      libs = { "drm" }
    },
}

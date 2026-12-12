-- Cairo 1.18.2 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.meson {
    meson = { options = {}, args = {}, auto_features = "disabled" },
    exports = {
        includes = { "@PREFIX@/include/cairo", "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "cairo" },
        binaries = {},
    },
}

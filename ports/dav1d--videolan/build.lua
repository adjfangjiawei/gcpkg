-- dav1d 1.5.1 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.meson {
    meson = { options = {}, args = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "dav1d" },
        binaries = { "@PREFIX@/bin" },
    },
}

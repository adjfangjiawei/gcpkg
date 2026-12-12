-- liblcms2 2.16 -- atomic Little CMS color management C library port.

local recipe = require("gcpkg.recipe")

return recipe.meson {
    meson = {
        options = {},
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "lcms2", "m", "pthread" },
        binaries = {},
    },
}

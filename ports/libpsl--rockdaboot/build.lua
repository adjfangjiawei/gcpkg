-- libpsl 0.21.5 -- Public Suffix List C library (official release tarball with PSL data; Meson build).
local recipe = require("gcpkg.recipe")

return recipe.meson {
    meson = {
        options = {},
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "psl" },
        binaries = {},
    },
}

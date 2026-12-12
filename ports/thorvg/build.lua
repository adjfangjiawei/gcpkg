-- thorvg 0.15.11 -- lightweight portable vector graphics engine (SVG, Lottie, Canvas).
local recipe = require("gcpkg.recipe")

return recipe.meson {
    meson = { args = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "thorvg" },
        binaries = {},
    },
}

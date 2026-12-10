-- thorvg 0.15.11 -- lightweight portable vector graphics engine (SVG, Lottie, Canvas).
local recipe = require("gcpkg.recipe")

return recipe.meson {
    name = "thorvg",
    version = "0.15.11",
    license = "MIT",
    homepage = "https://www.thorvg.org",
    description = "Lightweight portable vector graphics engine supporting SVG, Lottie, and Canvas",
    source = {
        url = "https://codeload.github.com/thorvg/thorvg/tar.gz/refs/tags/v0.15.11",
        strip = 1,
    },
    dependencies = {},
    meson = { args = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "thorvg" },
        binaries = {},
    },
}

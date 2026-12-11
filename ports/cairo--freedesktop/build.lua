-- Cairo 1.18.2 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.meson {
    name = "cairo--freedesktop",
    version = "1.18.2",
    license = "LGPL-2.1 OR MPL-1.1",
    homepage = "https://www.cairographics.org",
    description = "2D vector graphics library with support for multiple output devices",
    source = {
        url = "https://www.cairographics.org/releases/cairo-1.18.2.tar.xz",
        strip = 1,
    },
    dependencies = { "zlib--madler", "libpng--pnggroup", "freetype", "fontconfig--freedesktop", "pixman--freedesktop" },
    meson = { options = {}, args = {}, auto_features = "disabled" },
    exports = {
        includes = { "@PREFIX@/include/cairo", "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "cairo" },
        binaries = {},
    },
}

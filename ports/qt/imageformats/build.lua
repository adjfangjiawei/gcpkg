-- qt-imageformats 6.8.2 -- official standalone Qt 6 add-on module (qtimageformats).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "qt/imageformats",
    version = "6.8.2",
    license = "LGPL-3.0/GPL-2.0/GPL-3.0",
    homepage = "https://www.qt.io/",
    description = "Qt 6 extra image format plugins (TIFF, WebP, TGA, ICNS, WBMP)",
    source = {
        url = "https://codeload.github.com/qt/qtimageformats/tar.gz/refs/tags/v6.8.2",
        strip = 1,
    },
    dependencies = { "qt/gui", "libwebp--webmproject", "libtiff" },
    cmake = {
        generator = "Ninja",
        defines = function(ctx)
            local core = ctx.dep("qt-core")
            local d = { CMAKE_INSTALL_LIBDIR = "lib" }
            if core and core.prefix then
                d.QT_HOST_PATH = core.prefix
            end
            return d
        end,
    },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/QtImageFormats" },
        libdirs = { "@LIBDIR@" },
        libs = {  },
        binaries = { "@PREFIX@/bin" },
    },
}

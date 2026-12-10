-- qt-svg 6.8.2 -- official standalone Qt 6 add-on module (qtsvg).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "qt-svg",
    version = "6.8.2",
    license = "LGPL-3.0/GPL-2.0/GPL-3.0",
    homepage = "https://www.qt.io/",
    description = "Qt 6 SVG rendering and SVG widgets module",
    source = {
        url = "https://codeload.github.com/qt/qtsvg/tar.gz/refs/tags/v6.8.2",
        strip = 1,
    },
    dependencies = { "qt-gui" },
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
        includes = { "@PREFIX@/include", "@PREFIX@/include/QtSvg" },
        libdirs = { "@LIBDIR@" },
        libs = { "Qt6Svg" },
        binaries = { "@PREFIX@/bin" },
    },
}

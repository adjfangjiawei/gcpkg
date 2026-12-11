-- qt-declarative 6.8.2 -- official standalone Qt 6 add-on module (qtdeclarative).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "qt/declarative",
    version = "6.8.2",
    license = "LGPL-3.0/GPL-2.0/GPL-3.0",
    homepage = "https://www.qt.io/",
    description = "Qt 6 Declarative (QML engine and Qt Quick scene graph)",
    source = {
        url = "https://codeload.github.com/qt/qtdeclarative/tar.gz/refs/tags/v6.8.2",
        strip = 1,
    },
    dependencies = { "qt/gui", "qt/network", "qt/shadertools" },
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
        includes = { "@PREFIX@/include", "@PREFIX@/include/QtQml" },
        libdirs = { "@LIBDIR@" },
        libs = { "Qt6Qml", "Qt6Quick" },
        binaries = { "@PREFIX@/bin" },
    },
}

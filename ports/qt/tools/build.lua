-- qt-tools 6.8.2 -- official standalone Qt 6 add-on module (qttools).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "qt/tools",
    version = "6.8.2",
    license = "LGPL-3.0/GPL-2.0/GPL-3.0",
    homepage = "https://www.qt.io/",
    description = "Qt 6 Developer Tools (Linguist, Designer, UiTools, Help)",
    source = {
        url = "https://codeload.github.com/qt/qttools/tar.gz/refs/tags/v6.8.2",
        strip = 1,
    },
    dependencies = { "qt/widgets", "qt/xml" },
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
        includes = { "@PREFIX@/include", "@PREFIX@/include/QtUiTools" },
        libdirs = { "@LIBDIR@" },
        libs = { "Qt6UiTools", "Qt6Help" },
        binaries = { "@PREFIX@/bin" },
    },
}

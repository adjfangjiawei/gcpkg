-- qt-widgets 6.8.2 -- atomic Qt 6 QtWidgets submodule port.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    name = "qt-widgets",
    version = "6.8.2",
    license = "LGPL-3.0/GPL-2.0/GPL-3.0",
    homepage = "https://www.qt.io/",
    description = "Atomic Qt 6 Widgets desktop UI toolkit library",
    source = {
        url = "https://codeload.github.com/qt/qtbase/tar.gz/refs/tags/v6.8.2",
        strip = 1,
    },
    dependencies = { "qt-gui" },
    cmake = {
        generator = "Ninja",
        no_probe = false,
        defines = function(ctx)
            local core = ctx.dep("qt-core")
            local d = { CMAKE_INSTALL_LIBDIR = "lib" }
            if core and core.prefix then
                d.QT_HOST_PATH = core.prefix
            end
            return d
        end,
    },
    post_install = function(ctx)
        -- Prune lower-layer QtBase libs/headers owned by sibling atomic ports so
        -- this prefix installs ONLY Qt6Widgets with zero file/symbol duplication.
        for _, lib in ipairs({ "Qt6Network", "Qt6Sql", "Qt6Test", "Qt6DBus", "Qt6Gui", "Qt6OpenGL", "Qt6PrintSupport", "Qt6Core", "Qt6Xml", "Qt6Concurrent" }) do
            for _, ext in ipairs({ ".a", ".so", ".prl" }) do
                fs.rm(util.join(ctx.prefix, "lib", "lib" .. lib .. ext))
            end
            fs.rm(util.join(ctx.prefix, "lib", "cmake", lib))
            fs.rm(util.join(ctx.prefix, "lib", "pkgconfig", lib .. ".pc"))
        end
        for _, hdr in ipairs({ "QtNetwork", "QtSql", "QtTest", "QtDBus", "QtGui", "QtOpenGL", "QtPrintSupport", "QtCore", "QtXml", "QtConcurrent" }) do
            fs.rm(util.join(ctx.prefix, "include", hdr))
        end
    end,
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/QtWidgets" },
        libdirs = { "@LIBDIR@" },
        libs = { "Qt6Widgets" },
        binaries = {},
    },
}

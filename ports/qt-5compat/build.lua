-- qt-5compat 6.8.2 -- official standalone Qt 6 add-on module (qt5compat).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "qt-5compat",
    version = "6.8.2",
    license = "LGPL-3.0/GPL-2.0/GPL-3.0",
    homepage = "https://www.qt.io/",
    description = "Qt 6 Core5Compat legacy Qt 5 compatibility APIs",
    source = {
        url = "https://codeload.github.com/qt/qt5compat/tar.gz/refs/tags/v6.8.2",
        strip = 1,
    },
    dependencies = { "qt-core" },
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
        includes = { "@PREFIX@/include", "@PREFIX@/include/QtCore5Compat" },
        libdirs = { "@LIBDIR@" },
        libs = { "Qt6Core5Compat" },
        binaries = { "@PREFIX@/bin" },
    },
}

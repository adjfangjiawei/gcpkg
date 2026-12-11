-- qt-remoteobjects 6.8.2 -- official standalone Qt 6 add-on module (qtremoteobjects).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "qt/remoteobjects",
    version = "6.8.2",
    license = "LGPL-3.0/GPL-2.0/GPL-3.0",
    homepage = "https://www.qt.io/",
    description = "Qt 6 Remote Objects IPC/RPC module",
    source = {
        url = "https://codeload.github.com/qt/qtremoteobjects/tar.gz/refs/tags/v6.8.2",
        strip = 1,
    },
    dependencies = { "qt/network" },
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
        includes = { "@PREFIX@/include", "@PREFIX@/include/QtRemoteObjects" },
        libdirs = { "@LIBDIR@" },
        libs = { "Qt6RemoteObjects" },
        binaries = { "@PREFIX@/bin" },
    },
}

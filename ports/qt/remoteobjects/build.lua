-- qt-remoteobjects 6.8.2 -- official standalone Qt 6 add-on module (qtremoteobjects).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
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

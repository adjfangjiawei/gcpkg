-- qt-core 6.8.2 -- atomic Qt 6 Core library + host tools (moc, rcc, syncqt).
local recipe = require("gcpkg.recipe")
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")

return recipe.cmake {
    cmake = {
        generator = "Ninja",
        no_probe = false,
        defines = {
            CMAKE_INSTALL_LIBDIR = "lib",
        },
    },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/QtCore" },
        libdirs = { "@LIBDIR@" },
        libs = { "Qt6Core" },
        binaries = { "@PREFIX@/bin", "@PREFIX@/libexec" },
        link_flags = { "-lpthread", "-ldl" },
    },
}

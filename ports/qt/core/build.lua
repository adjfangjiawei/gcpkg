-- qt-core 6.8.2 -- atomic Qt 6 Core library + host tools (moc, rcc, syncqt).
local recipe = require("gcpkg.recipe")
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")

return recipe.cmake {
    name = "qt/core",
    version = "6.8.2",
    license = "LGPL-3.0/GPL-2.0/GPL-3.0",
    homepage = "https://www.qt.io/",
    description = "Atomic Qt 6 Core module (QObject, containers, event loop, threads, JSON, regex, moc/rcc)",
    source = {
        url = "https://codeload.github.com/qt/qtbase/tar.gz/refs/tags/v6.8.2",
        strip = 1,
    },
    dependencies = { "zlib--madler", "pcre2--pcre2project" },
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

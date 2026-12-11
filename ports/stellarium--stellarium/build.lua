-- stellarium--stellarium 26.3 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "stellarium--stellarium",
    version = "26.3",
    license = "GPL-2.0-or-later",
    homepage = "https://stellarium.org",
    description = "Stellarium open-source 3D desktop planetarium application",
    abi_surface = "tool",
    source = {
        url = "https://codeload.github.com/Stellarium/stellarium/tar.gz/refs/tags/v26.3",
        strip = 1,
    },
    dependencies = { "qt/base", "zlib--madler" },
    cmake = {
        defines = {
            ENABLE_TESTING = "OFF",
            ENABLE_SHOWMYSKY = "OFF",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {},
        binaries = { "@PREFIX@/bin" },
    },
}

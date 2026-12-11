-- upx 5.0.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "upx",
    version = "5.0.0",
    license = "GPL-2.0-or-later",
    homepage = "https://upx.github.io",
    description = "Ultimate Packer for eXecutables (fast executable compressor)",
    source = {
        url = "https://github.com/upx/upx/releases/download/v5.0.0/upx-5.0.0-src.tar.xz",
        strip = 1,
    },
    dependencies = {  },
    cmake = {
        defines = {
            CMAKE_C_FLAGS = "-funsigned-char",
            CMAKE_CXX_FLAGS = "-funsigned-char",
        },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {  },
        binaries = { "@PREFIX@/bin" },
    },
}

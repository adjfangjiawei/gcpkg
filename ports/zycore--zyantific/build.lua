-- zycore 1.5.1 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "zycore--zyantific",
    version = "1.5.1",
    license = "MIT",
    homepage = "https://github.com/zyantific/zycore-c",
    description = "Internal core library providing platform-independent types and macros for Zydis",
    source = {
        url = "https://codeload.github.com/zyantific/zycore-c/tar.gz/refs/tags/v1.5.1",
        strip = 1,
    },
    dependencies = {  },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "Zycore" },
        binaries = {},
    },
}

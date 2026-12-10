-- yasm 1.3.0 -- modular x86/x86_64 assembler.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "yasm",
    version = "1.3.0",
    license = "BSD-2-Clause",
    homepage = "https://yasm.tortall.net",
    description = "Complete rewrite of the NASM assembler supporting x86 and AMD64",
    source = {
        url = "https://www.tortall.net/projects/yasm/releases/yasm-1.3.0.tar.gz",
        strip = 1,
    },
    dependencies = {},
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "yasm" },
        binaries = { "@PREFIX@/bin" },
    },
}

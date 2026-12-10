-- blend2d 0.11.4 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "blend2d",
    version = "0.11.4",
    license = "Zlib",
    homepage = "https://blend2d.com",
    description = "2D Vector Graphics Engine Powered by a JIT Compiler (AsmJit)",
    source = {
        url = "https://blend2d.com/download/blend2d-0.11.4.tar.gz",
        strip = 1,
    },
    dependencies = { "asmjit" },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "blend2d" },
        binaries = {},
    },
}

-- asmjit master -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "asmjit",
    version = "master",
    license = "Zlib",
    homepage = "https://asmjit.com",
    description = "Machine code generation JIT assembler library for C++ (x86/x64/AArch64)",
    source = {
        url = "https://codeload.github.com/asmjit/asmjit/tar.gz/refs/heads/master",
        strip = 1,
    },
    dependencies = {  },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "asmjit" },
        binaries = {},
    },
}

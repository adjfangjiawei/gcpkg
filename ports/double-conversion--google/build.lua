-- double-conversion 3.3.1 -- V8/Chromium binary-decimal floating point conversion library.
local recipe = require("gcpkg.recipe")
return recipe.cmake {
    name = "double-conversion--google",
    version = "3.3.1",
    license = "BSD-3-Clause",
    homepage = "https://github.com/google/double-conversion",
    description = "Efficient binary-decimal and decimal-binary routines for IEEE doubles (from V8/Chromium)",
    source = {
        url = "https://codeload.github.com/google/double-conversion/tar.gz/refs/tags/v3.3.1",
        strip = 1,
    },
    dependencies = {},
    cmake = { generator = "Ninja", defines = {} },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/double-conversion" },
        libdirs = { "@LIBDIR@" },
        libs = { "double-conversion" },
        binaries = {},
    },
}

-- double-conversion 3.3.1 -- V8/Chromium binary-decimal floating point conversion library.
local recipe = require("gcpkg.recipe")
return recipe.cmake {
    cmake = { generator = "Ninja", defines = {} },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/double-conversion" },
        libdirs = { "@LIBDIR@" },
        libs = { "double-conversion" },
        binaries = {},
    },
}

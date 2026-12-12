-- highway 1.2.0 -- Google/Chromium performance-portable C++ SIMD library.
local recipe = require("gcpkg.recipe")
return recipe.cmake {
    cmake = {
        generator = "Ninja",
        defines = {
            ATOMICS_LOCK_FREE_INSTRUCTIONS = "1",
        },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "hwy", "hwy_contrib" },
        binaries = {},
    },
}

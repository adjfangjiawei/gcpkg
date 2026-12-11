-- highway 1.2.0 -- Google/Chromium performance-portable C++ SIMD library.
local recipe = require("gcpkg.recipe")
return recipe.cmake {
    name = "highway--google",
    version = "1.2.0",
    license = "Apache-2.0",
    homepage = "https://github.com/google/highway",
    description = "Performance-portable, length-agnostic C++ SIMD library (used by Chromium, JPEG XL, Gemma)",
    source = {
        url = "https://codeload.github.com/google/highway/tar.gz/refs/tags/1.2.0",
        strip = 1,
    },
    dependencies = {},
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

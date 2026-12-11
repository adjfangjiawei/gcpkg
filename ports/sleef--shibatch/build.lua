-- sleef 3.8 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "sleef--shibatch",
    version = "3.8",
    license = "BSL-1.0",
    homepage = "https://sleef.org",
    description = "SIMD Library for Evaluating Elementary Functions (vectorized math library)",
    source = {
        url = "https://codeload.github.com/shibatch/sleef/tar.gz/refs/tags/3.8",
        strip = 1,
    },
    dependencies = {  },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "sleef" },
        binaries = {},
    },
}

-- i18n-cpp--zauguin 0.0.2024-1d8dd3e -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "i18n-cpp--zauguin",
    version = "0.0.2024-1d8dd3e",
    license = "MIT",
    homepage = "https://github.com/zauguin/i18n-cpp",
    description = "Lightweight C++ internationalization (i18n) library",

    source = {
        url = "https://codeload.github.com/zauguin/i18n-cpp/tar.gz/1d8dd3e53bc0",
        strip = 1,
    },
    dependencies = {},
    cmake = {
        defines = {
            BUILD_SHARED_LIBS = "OFF",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "i18n" },
    },
}

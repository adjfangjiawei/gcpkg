-- i18n-cpp--zauguin 0.0.2024-1d8dd3e -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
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

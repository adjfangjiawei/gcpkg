-- leptonica--danbloomberg 1.87.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        defines = {
            BUILD_PROG = "OFF",
            SW_BUILD = "OFF",
            BUILD_SHARED_LIBS = "OFF",
            ENABLE_OPENJPEG = "OFF",
            ENABLE_GIF = "OFF",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "leptonica" },
        link_flags = { "-lm" },
    },
}

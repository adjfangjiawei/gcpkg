-- libsoxr 0.1.3 -- atomic core SoX Resampler library (without libsoxr-lsr wrapper).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        defines = {
            WITH_LSR_BINDINGS = "OFF",
        },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "soxr" },
        binaries = {},
    },
}

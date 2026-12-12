-- fftw 3.3.10 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        defines = {
            CMAKE_BUILD_TYPE = "Release",
            CMAKE_INSTALL_LIBDIR = "lib",
            HAVE_LIBM = "TRUE",
            LIBM_LIBRARY = "m",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "fftw3" },
        link_flags = { "-lm" },
        binaries = {},
    },
}

-- ddj-store--d-d-j 0.0.2019-d7d1b56 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        defines = {
            CMAKE_CUDA_COMPILER_FORCED = "TRUE",
            CMAKE_CUDA_COMPILER_WORKS = "TRUE",
            CMAKE_CUDA_FLAGS = "-allow-unsupported-compiler",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {},
        binaries = { "@PREFIX@/bin" },
    },
}

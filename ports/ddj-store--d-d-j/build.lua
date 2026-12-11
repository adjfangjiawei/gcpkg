-- ddj-store--d-d-j 0.0.2019-d7d1b56 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "ddj-store--d-d-j",
    version = "0.0.2019-d7d1b56",
    license = "MIT",
    homepage = "https://github.com/d-d-j/ddj_store",
    description = "Distributed time-series database on CUDA GPU cluster (ddj_store)",
    compat_ring = 3,
    driver_binding = "hard",
    source = {
        url = "https://codeload.github.com/d-d-j/ddj_store/tar.gz/d7d1b56c0067",
        strip = 1,
    },
    dependencies = { "nvidia" },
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

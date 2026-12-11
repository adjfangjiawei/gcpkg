-- heavydb--heavyai 10.0.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "heavydb--heavyai",
    version = "10.0.0",
    license = "Apache-2.0",
    homepage = "https://github.com/heavyai/heavydb",
    description = "HeavyDB (formerly OmniSciDB / MapD) GPU-accelerated SQL analytics database",
    compat_ring = 3,
    driver_binding = "hard",
    source = {
        url = "https://codeload.github.com/heavyai/heavydb/tar.gz/refs/tags/v10.0.0",
        strip = 1,
    },
    dependencies = { "nvidia", "boost--boostorg", "llvm", "openssl", "curl" },
    cmake = {
        defines = {
            CMAKE_CUDA_COMPILER_FORCED = "TRUE",
            CMAKE_CUDA_COMPILER_WORKS = "TRUE",
            CMAKE_CUDA_FLAGS = "-allow-unsupported-compiler",
            ENABLE_TESTS = "OFF",
            ENABLE_CUDA = "ON",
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

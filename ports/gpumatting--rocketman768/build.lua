-- gpumatting--rocketman768 0.0.2019-b005eb4 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "gpumatting--rocketman768",
    version = "0.0.2019-b005eb4",
    license = "MIT",
    homepage = "https://github.com/rocketman768/gpumatting",
    description = "GPU-accelerated alpha matting algorithms in CUDA C++",
    compat_ring = 3,
    driver_binding = "hard",
    source = {
        url = "https://codeload.github.com/rocketman768/gpumatting/tar.gz/b005eb41c99e",
        strip = 1,
    },
    dependencies = { "nvidia", "opencv" },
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

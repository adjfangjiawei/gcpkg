-- ncnn 20241226 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "ncnn--tencent",
    version = "20241226",
    license = "BSD-3-Clause",
    homepage = "https://github.com/Tencent/ncnn",
    description = "High-performance neural network inference framework optimized for mobile and edge",
    source = {
        url = "https://codeload.github.com/Tencent/ncnn/tar.gz/refs/tags/20241226",
        strip = 1,
    },
    dependencies = {  },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "ncnn" },
        binaries = {},
    },
}

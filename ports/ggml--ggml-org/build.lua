-- ggml 1.2.0 -- standalone atomic tensor library for machine learning (extracted from llama.cpp).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "ggml--ggml-org",
    version = "1.2.0",
    license = "MIT",
    homepage = "https://github.com/ggml-org/ggml",
    description = "Atomic GGML tensor library for machine learning (CPU/CUDA/Vulkan/Metal backends)",
    source = {
        url = "https://codeload.github.com/ggml-org/ggml/tar.gz/refs/tags/v1.2.0",
        strip = 1,
    },
    dependencies = {},
    cmake = { generator = "Ninja", defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "ggml", "ggml-base", "ggml-cpu" },
        link_flags = { "-lpthread", "-lm" },
        binaries = {},
    },
}

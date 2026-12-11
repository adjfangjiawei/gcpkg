-- llama.cpp b4790 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "llama-cpp--ggml-org",
    version = "b4790",
    license = "MIT",
    homepage = "https://github.com/ggml-org/llama.cpp",
    description = "LLM inference engine in C/C++ with CPU/CUDA/Vulkan/Metal backends",
    source = {
        url = "https://codeload.github.com/ggml-org/llama.cpp/tar.gz/refs/tags/b4790",
        strip = 1,
    },
    dependencies = {},
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "llama", "ggml", "ggml-base", "ggml-cpu" },
        binaries = { "@PREFIX@/bin" },
    },
}

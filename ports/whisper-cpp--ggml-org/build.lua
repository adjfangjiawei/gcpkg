-- whisper-cpp 1.7.4 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "whisper-cpp--ggml-org",
    version = "1.7.4",
    license = "MIT",
    homepage = "https://github.com/ggml-org/whisper.cpp",
    description = "High-performance C/C++ port of OpenAI Whisper speech-to-text inference",
    source = {
        url = "https://codeload.github.com/ggml-org/whisper.cpp/tar.gz/refs/tags/v1.7.4",
        strip = 1,
    },
    dependencies = {  },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "whisper", "ggml", "ggml-cpu", "ggml-base" },
        link_flags = { "-lpthread", "-lm" },
        binaries = { "@PREFIX@/bin" },
    },
}

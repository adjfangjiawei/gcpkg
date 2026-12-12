-- whisper-cpp 1.7.4 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "whisper", "ggml", "ggml-cpu", "ggml-base" },
        link_flags = { "-lpthread", "-lm" },
        binaries = { "@PREFIX@/bin" },
    },
}

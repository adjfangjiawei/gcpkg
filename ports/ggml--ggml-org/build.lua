-- ggml 1.2.0 -- standalone atomic tensor library for machine learning (extracted from llama.cpp).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = { generator = "Ninja", defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "ggml", "ggml-base", "ggml-cpu" },
        link_flags = { "-lpthread", "-lm" },
        binaries = {},
    },
}

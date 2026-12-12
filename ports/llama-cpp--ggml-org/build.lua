-- llama.cpp b4790 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "llama", "ggml", "ggml-base", "ggml-cpu" },
        binaries = { "@PREFIX@/bin" },
    },
}

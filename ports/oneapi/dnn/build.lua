-- oneapi/dnn 3.14.2 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        defines = {
            ONEDNN_LIBRARY_TYPE = "STATIC",
            ONEDNN_BUILD_TESTS = "OFF",
            ONEDNN_BUILD_EXAMPLES = "OFF",
            ONEDNN_CPU_RUNTIME = "TBB",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "dnnl" },
        link_flags = { "-lpthread", "-ldl", "-lm" },
    },
}

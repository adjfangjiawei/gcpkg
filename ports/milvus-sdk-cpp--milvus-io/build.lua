-- milvus-sdk-cpp--milvus-io 3.0.7 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        defines = {
            MILVUS_BUILD_TEST = "OFF",
            MILVUS_WITH_EXAMPLES = "OFF",
            BUILD_SHARED_LIBS = "OFF",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "milvus_sdk" },
        link_flags = { "-lpthread" },
    },
}

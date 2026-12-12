-- minio-cpp--minio 1.0.1 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        defines = {
            BUILD_SHARED_LIBS = "OFF",
            MINIO_CPP_BUILD_EXAMPLES = "OFF",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "miniocpp" },
        link_flags = { "-lpthread" },
    },
}

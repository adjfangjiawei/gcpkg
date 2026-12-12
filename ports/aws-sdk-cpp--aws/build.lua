-- aws-sdk-cpp--aws 1.11.949 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        defines = {
            BUILD_ONLY = "core;s3",
            ENABLE_TESTING = "OFF",
            AUTORUN_UNIT_TESTS = "OFF",
            BUILD_SHARED_LIBS = "OFF",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "aws-cpp-sdk-s3", "aws-cpp-sdk-core" },
        link_flags = { "-lpthread", "-ldl" },
    },
}

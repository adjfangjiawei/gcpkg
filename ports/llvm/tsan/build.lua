-- llvm/tsan 19.1.7 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        defines = {
            COMPILER_RT_BUILD_BUILTINS = "OFF",
            COMPILER_RT_BUILD_SANITIZERS = "ON",
            COMPILER_RT_SANITIZERS_TO_BUILD = "tsan",
            COMPILER_RT_BUILD_XRAY = "OFF",
            COMPILER_RT_BUILD_LIBFUZZER = "OFF",
            COMPILER_RT_BUILD_PROFILE = "OFF",
            COMPILER_RT_INCLUDE_TESTS = "OFF",
        },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "clang_rt.tsan-x86_64" },
        link_flags = { "-lpthread", "-ldl", "-lm" },
    },
}

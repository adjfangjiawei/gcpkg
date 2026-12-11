-- llvm/tsan 19.1.7 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "llvm/tsan",
    version = "19.1.7",
    license = "Apache-2.0 WITH LLVM-exception",
    homepage = "https://compiler-rt.llvm.org",
    description = "LLVM compiler-rt ThreadSanitizer (TSan) runtime library",

    source = {
        url = "https://github.com/llvm/llvm-project/releases/download/llvmorg-19.1.7/compiler-rt-19.1.7.src.tar.xz",
        strip = 1,
    },
    dependencies = { "llvm" },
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

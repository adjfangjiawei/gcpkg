-- Pure build procedure for llvm-project/libcxx (upstream monorepo path: libcxx).
-- All static metadata, source extract_paths, and explicit dependencies live in features.yaml.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        generator = "Ninja",
        subdir = "runtimes",
        defines = {
            LLVM_ENABLE_RUNTIMES = "libcxx",
            LIBCXX_CXX_ABI = "libcxxabi",
            LIBCXX_USE_COMPILER_RT = "OFF",
        },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "c++" },
        binaries = {  },
    },
}

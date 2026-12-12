-- Pure build procedure for llvm-project/libcxxabi (upstream monorepo path: libcxxabi).
-- All static metadata, source extract_paths, and explicit dependencies live in features.yaml.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        generator = "Ninja",
        subdir = "runtimes",
        defines = {
            LLVM_ENABLE_RUNTIMES = "libcxxabi",
            LIBCXXABI_USE_LLVM_UNWINDER = "ON",
        },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "c++abi" },
        binaries = {  },
    },
}

-- Pure build procedure for llvm-project/libc (upstream monorepo path: libc).
-- All static metadata, source extract_paths, and explicit dependencies live in features.yaml.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        generator = "Ninja",
        subdir = "runtimes",
        defines = {
            LLVM_ENABLE_RUNTIMES = "libc",
        },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "llvmlibc" },
        binaries = {  },
    },
}

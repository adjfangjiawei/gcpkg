-- Pure build procedure for llvm-project/libunwind (upstream monorepo path: libunwind).
-- All static metadata, source extract_paths, and explicit dependencies live in features.yaml.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        generator = "Ninja",
        subdir = "runtimes",
        defines = {
            LLVM_ENABLE_RUNTIMES = "libunwind",
            LIBUNWIND_ENABLE_SHARED = "ON",
            LIBUNWIND_ENABLE_STATIC = "ON",
        },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "unwind" },
        binaries = {  },
    },
}

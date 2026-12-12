-- Pure build procedure for llvm-project/clang/serialization (upstream monorepo path: clang/lib/serialization).
-- All static metadata, source extract_paths, and explicit dependencies live in features.yaml.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        generator = "Ninja",
        subdir = "clang",
        defines = {
            CLANG_INCLUDE_TESTS = "OFF",
        },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "clangSerialization" },
        binaries = {  },
    },
}

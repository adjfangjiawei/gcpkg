-- Pure build procedure for llvm-project/clang-tools-extra/clang-tidy/core (upstream monorepo path: clang-tools-extra/clang-tidy).
-- All static metadata, source extract_paths, and explicit dependencies live in features.yaml.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        generator = "Ninja",
        subdir = "clang-tools-extra",
        defines = {

        },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "clangTidy", "clangTidyUtils" },
        binaries = {  },
    },
}

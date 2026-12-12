-- Pure build procedure for llvm-project/llvm/tools/llvm-tblgen (upstream monorepo path: llvm/utils/TableGen).
-- All static metadata, source extract_paths, and explicit dependencies live in features.yaml.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        generator = "Ninja",
        subdir = "llvm",
        defines = {
            LLVM_TARGETS_TO_BUILD = "",
            LLVM_INCLUDE_TESTS = "OFF",
            LLVM_INCLUDE_EXAMPLES = "OFF",
        },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {  },
        binaries = { "@PREFIX@/bin" },
    },
}

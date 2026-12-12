-- Pure build procedure for llvm-project/llvm/target/arm (upstream monorepo path: llvm/lib/Target/ARM).
-- All static metadata, source extract_paths, and explicit dependencies live in features.yaml.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        generator = "Ninja",
        subdir = "llvm",
        defines = {
            LLVM_TARGETS_TO_BUILD = "ARM",
            LLVM_INCLUDE_TESTS = "OFF",
        },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "LLVMARMCodeGen", "LLVMARMAsmParser", "LLVMARMDisassembler", "LLVMARMDesc", "LLVMARMInfo" },
        binaries = {  },
    },
}

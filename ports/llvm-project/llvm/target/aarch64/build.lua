-- Pure build procedure for llvm-project/llvm/target/aarch64 (upstream monorepo path: llvm/lib/Target/AArch64).
-- All static metadata, source extract_paths, and explicit dependencies live in features.yaml.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        generator = "Ninja",
        subdir = "llvm",
        defines = {
            LLVM_TARGETS_TO_BUILD = "AArch64",
            LLVM_INCLUDE_TESTS = "OFF",
        },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "LLVMAArch64CodeGen", "LLVMAArch64AsmParser", "LLVMAArch64Disassembler", "LLVMAArch64Desc", "LLVMAArch64Info" },
        binaries = {  },
    },
}

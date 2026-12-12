-- Pure build procedure for llvm-project/llvm/target/x86 (upstream monorepo path: llvm/lib/Target/X86).
-- All static metadata, source extract_paths, and explicit dependencies live in features.yaml.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        generator = "Ninja",
        subdir = "llvm",
        defines = {
            LLVM_TARGETS_TO_BUILD = "X86",
            LLVM_INCLUDE_TESTS = "OFF",
        },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "LLVMX86CodeGen", "LLVMX86AsmParser", "LLVMX86Disassembler", "LLVMX86Desc", "LLVMX86Info" },
        binaries = {  },
    },
}

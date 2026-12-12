-- Pure build procedure for llvm-project/llvm/target/webassembly (upstream monorepo path: llvm/lib/Target/WebAssembly).
-- All static metadata, source extract_paths, and explicit dependencies live in features.yaml.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        generator = "Ninja",
        subdir = "llvm",
        defines = {
            LLVM_TARGETS_TO_BUILD = "WebAssembly",
            LLVM_INCLUDE_TESTS = "OFF",
        },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "LLVMWebAssemblyCodeGen", "LLVMWebAssemblyAsmParser", "LLVMWebAssemblyDisassembler", "LLVMWebAssemblyDesc", "LLVMWebAssemblyInfo" },
        binaries = {  },
    },
}

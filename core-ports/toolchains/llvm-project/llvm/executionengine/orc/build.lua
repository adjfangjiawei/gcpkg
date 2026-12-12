-- Pure build procedure for llvm-project/llvm/executionengine/orc (upstream monorepo path: llvm/lib/ExecutionEngine/Orc).
-- All static metadata, source extract_paths, and explicit dependencies live in features.yaml.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        generator = "Ninja",
        subdir = "llvm",
        defines = {
            LLVM_INCLUDE_TESTS = "OFF",
        },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "LLVMOrcJIT", "LLVMJITLink", "LLVMExecutionEngine" },
        binaries = {  },
    },
}

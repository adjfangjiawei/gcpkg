-- Pure build procedure for llvm-project/llvm/debuginfo/pdb (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    pre_build = function(ctx)
        local llvm_mod = ctx.load_rule("toolchains/llvm-project/build-rules", "llvm")
        llvm_mod.prepare(ctx, {
            target = "LLVMDebugInfoPDB",
            subdir = "lib/DebugInfo/PDB",
            headers = { "llvm/DebugInfo/PDB" },
            dep_libs = { { dep = "toolchains/llvm-project/llvm/binaryformat", lib = "LLVMBinaryFormat" }, { dep = "toolchains/llvm-project/llvm/object", lib = "LLVMObject" }, { dep = "toolchains/llvm-project/llvm/debuginfo/codeview", lib = "LLVMDebugInfoCodeView" }, { dep = "toolchains/llvm-project/llvm/debuginfo/msf", lib = "LLVMDebugInfoMSF" }, { dep = "toolchains/llvm-project/llvm/support", lib = "LLVMSupport" } },
            system_libs = {  },
        })
    end,
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "LLVMDebugInfoPDB" },
        link_flags = {  },
        binaries = {},
    },
}

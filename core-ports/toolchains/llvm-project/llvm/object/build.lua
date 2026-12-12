-- Pure build procedure for llvm-project/llvm/object (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    pre_build = function(ctx)
        local llvm_mod = ctx.load_rule("toolchains/llvm-project/build-rules", "llvm")
        llvm_mod.prepare(ctx, {
            target = "LLVMObject",
            subdir = "lib/Object",
            headers = { "llvm/Object" },
            dep_libs = { { dep = "toolchains/llvm-project/llvm/binaryformat", lib = "LLVMBinaryFormat" }, { dep = "toolchains/llvm-project/llvm/bitstream", lib = "LLVMBitstreamReader" }, { dep = "toolchains/llvm-project/llvm/mc", lib = "LLVMMC" }, { dep = "toolchains/llvm-project/llvm/targetparser", lib = "LLVMTargetParser" }, { dep = "toolchains/llvm-project/llvm/textapi", lib = "LLVMTextAPI" }, { dep = "toolchains/llvm-project/llvm/support", lib = "LLVMSupport" } },
            system_libs = {  },
        })
    end,
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "LLVMObject" },
        link_flags = {  },
        binaries = {},
    },
}

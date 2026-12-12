-- Pure build procedure for llvm-project/llvm/binaryformat (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    pre_build = function(ctx)
        local llvm_mod = ctx.load_rule("llvm-project/build-rules", "llvm")
        llvm_mod.prepare(ctx, {
            target = "LLVMBinaryFormat",
            subdir = "lib/BinaryFormat",
            headers = { "llvm/BinaryFormat" },
            dep_libs = { { dep = "llvm-project/llvm/support", lib = "LLVMSupport" }, { dep = "llvm-project/llvm/targetparser", lib = "LLVMTargetParser" } },
            system_libs = {  },
        })
    end,
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "LLVMBinaryFormat" },
        link_flags = {  },
        binaries = {},
    },
}

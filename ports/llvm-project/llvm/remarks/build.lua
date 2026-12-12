-- Pure build procedure for llvm-project/llvm/remarks (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    pre_build = function(ctx)
        local llvm_mod = ctx.load_rule("llvm-project/build-rules", "llvm")
        llvm_mod.prepare(ctx, {
            target = "LLVMRemarks",
            subdir = "lib/Remarks",
            headers = { "llvm/Remarks" },
            dep_libs = { { dep = "llvm-project/llvm/bitstream", lib = "LLVMBitstreamReader" }, { dep = "llvm-project/llvm/support", lib = "LLVMSupport" } },
            system_libs = {  },
        })
    end,
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "LLVMRemarks" },
        link_flags = {  },
        binaries = {},
    },
}

-- Pure build procedure for llvm-project/llvm/debuginfo/codeview (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    pre_build = function(ctx)
        local llvm_mod = ctx.load_rule("toolchains/llvm-project/build-rules", "llvm")
        llvm_mod.prepare(ctx, {
            target = "LLVMDebugInfoCodeView",
            subdir = "lib/DebugInfo/CodeView",
            headers = { "llvm/DebugInfo/CodeView" },
            dep_libs = { { dep = "toolchains/llvm-project/llvm/support", lib = "LLVMSupport" }, { dep = "toolchains/llvm-project/llvm/debuginfo/msf", lib = "LLVMDebugInfoMSF" } },
            system_libs = {  },
        })
    end,
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "LLVMDebugInfoCodeView" },
        link_flags = {  },
        binaries = {},
    },
}

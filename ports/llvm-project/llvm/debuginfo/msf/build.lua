-- Pure build procedure for llvm-project/llvm/debuginfo/msf (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    pre_build = function(ctx)
        local llvm_mod = ctx.load_rule("llvm-project/build-rules", "llvm")
        llvm_mod.prepare(ctx, {
            target = "LLVMDebugInfoMSF",
            subdir = "lib/DebugInfo/MSF",
            headers = { "llvm/DebugInfo/MSF" },
            dep_libs = { { dep = "llvm-project/llvm/support", lib = "LLVMSupport" } },
            system_libs = {  },
        })
    end,
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "LLVMDebugInfoMSF" },
        link_flags = {  },
        binaries = {},
    },
}

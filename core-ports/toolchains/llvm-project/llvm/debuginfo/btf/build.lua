-- Pure build procedure for llvm-project/llvm/debuginfo/btf (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    pre_build = function(ctx)
        local llvm_mod = ctx.load_rule("toolchains/llvm-project/build-rules", "llvm")
        llvm_mod.prepare(ctx, {
            target = "LLVMDebugInfoBTF",
            subdir = "lib/DebugInfo/BTF",
            headers = { "llvm/DebugInfo/BTF" },
            dep_libs = { { dep = "toolchains/llvm-project/llvm/support", lib = "LLVMSupport" } },
            system_libs = {  },
        })
    end,
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "LLVMDebugInfoBTF" },
        link_flags = {  },
        binaries = {},
    },
}

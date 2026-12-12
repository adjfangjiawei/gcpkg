-- Pure build procedure for llvm-project/llvm/debuginfo/symbolize (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    pre_build = function(ctx)
        local llvm_mod = ctx.load_rule("toolchains/llvm-project/build-rules", "llvm")
        llvm_mod.prepare(ctx, {
            target = "LLVMSymbolize",
            subdir = "lib/DebugInfo/Symbolize",
            headers = { "llvm/DebugInfo/Symbolize" },
            dep_libs = { { dep = "toolchains/llvm-project/llvm/debuginfo/dwarf", lib = "LLVMDebugInfoDWARF" }, { dep = "toolchains/llvm-project/llvm/debuginfo/pdb", lib = "LLVMDebugInfoPDB" }, { dep = "toolchains/llvm-project/llvm/object", lib = "LLVMObject" }, { dep = "toolchains/llvm-project/llvm/demangle", lib = "LLVMDemangle" }, { dep = "toolchains/llvm-project/llvm/support", lib = "LLVMSupport" } },
            system_libs = {  },
        })
    end,
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "LLVMSymbolize" },
        link_flags = {  },
        binaries = {},
    },
}

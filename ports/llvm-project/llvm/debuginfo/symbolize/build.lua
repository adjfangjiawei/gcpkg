-- Pure build procedure for llvm-project/llvm/debuginfo/symbolize (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    pre_build = function(ctx)
        local llvm_mod = ctx.load_rule("llvm-project/build-rules", "llvm")
        llvm_mod.prepare(ctx, {
            target = "LLVMSymbolize",
            subdir = "lib/DebugInfo/Symbolize",
            headers = { "llvm/DebugInfo/Symbolize" },
            dep_libs = { { dep = "llvm-project/llvm/debuginfo/dwarf", lib = "LLVMDebugInfoDWARF" }, { dep = "llvm-project/llvm/debuginfo/pdb", lib = "LLVMDebugInfoPDB" }, { dep = "llvm-project/llvm/object", lib = "LLVMObject" }, { dep = "llvm-project/llvm/demangle", lib = "LLVMDemangle" }, { dep = "llvm-project/llvm/support", lib = "LLVMSupport" } },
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

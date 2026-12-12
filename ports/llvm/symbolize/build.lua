-- llvm-symbolize 19.1.7 -- atomic LLVM component port (LLVMSymbolize).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    pre_build = function(ctx)
        local llvm_mod = ctx.load_rule("llvm/build-rules", "llvm")
        llvm_mod.prepare(ctx, {
            target = "LLVMSymbolize",
            subdir = "lib/DebugInfo/Symbolize",
            headers = { "llvm/DebugInfo/Symbolize" },
            dep_libs = { { dep = "llvm/debuginfodwarf", lib = "LLVMDebugInfoDWARF" }, { dep = "llvm/object", lib = "LLVMObject" }, { dep = "llvm/demangle", lib = "LLVMDemangle" }, { dep = "llvm/support", lib = "LLVMSupport" } },
            exclude_sources = {  },
            is_support = false,
            system_libs = {  },
        })
    end,
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "LLVMSymbolize" },
        link_flags = {},
        binaries = {},
    },
}

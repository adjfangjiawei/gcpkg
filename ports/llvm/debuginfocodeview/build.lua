-- llvm-debuginfocodeview 19.1.7 -- atomic LLVM component port (LLVMDebugInfoCodeView).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    pre_build = function(ctx)
        local llvm_mod = ctx.load_rule("llvm/build-rules", "llvm")
        llvm_mod.prepare(ctx, {
            target = "LLVMDebugInfoCodeView",
            subdir = "lib/DebugInfo/CodeView",
            headers = { "llvm/DebugInfo/CodeView" },
            dep_libs = { { dep = "llvm/debuginfomsf", lib = "LLVMDebugInfoMSF" }, { dep = "llvm/support", lib = "LLVMSupport" } },
            exclude_sources = {  },
            is_support = false,
            system_libs = {  },
        })
    end,
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "LLVMDebugInfoCodeView" },
        link_flags = {},
        binaries = {},
    },
}

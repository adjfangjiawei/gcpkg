-- llvm-debuginfomsf 19.1.7 -- atomic LLVM component port (LLVMDebugInfoMSF).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    pre_build = function(ctx)
        local llvm_mod = ctx.load_rule("llvm/build-rules", "llvm")
        llvm_mod.prepare(ctx, {
            target = "LLVMDebugInfoMSF",
            subdir = "lib/DebugInfo/MSF",
            headers = { "llvm/DebugInfo/MSF" },
            dep_libs = { { dep = "llvm/support", lib = "LLVMSupport" } },
            exclude_sources = {  },
            is_support = false,
            system_libs = {  },
        })
    end,
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "LLVMDebugInfoMSF" },
        link_flags = {},
        binaries = {},
    },
}

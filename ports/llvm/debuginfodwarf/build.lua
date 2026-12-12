-- llvm-debuginfodwarf 19.1.7 -- atomic LLVM component port (LLVMDebugInfoDWARF).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    pre_build = function(ctx)
        local llvm_mod = ctx.load_rule("llvm/build-rules", "llvm")
        llvm_mod.prepare(ctx, {
            target = "LLVMDebugInfoDWARF",
            subdir = "lib/DebugInfo/DWARF",
            headers = { "llvm/DebugInfo/DWARF" },
            dep_libs = { { dep = "llvm/object", lib = "LLVMObject" }, { dep = "llvm/binaryformat", lib = "LLVMBinaryFormat" }, { dep = "llvm/targetparser", lib = "LLVMTargetParser" }, { dep = "llvm/support", lib = "LLVMSupport" } },
            exclude_sources = {  },
            is_support = false,
            system_libs = {  },
        })
    end,
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "LLVMDebugInfoDWARF" },
        link_flags = {},
        binaries = {},
    },
}

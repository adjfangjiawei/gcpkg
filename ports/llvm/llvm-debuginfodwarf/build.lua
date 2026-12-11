-- llvm-debuginfodwarf 19.1.7 -- atomic LLVM component port (LLVMDebugInfoDWARF).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "llvm-debuginfodwarf",
    version = "19.1.7",
    license = "Apache-2.0 WITH LLVM-exception",
    homepage = "https://llvm.org",
    description = "LLVM DebugInfoDWARF library (DWARF v2-v5 debug information parser and symbolizer)",
    source = {
        url = "https://github.com/llvm/llvm-project/releases/download/llvmorg-19.1.7/llvm-19.1.7.src.tar.xz",
        strip = 1,
        extract_paths = { "*/lib/DebugInfo/DWARF/*", "*/include/llvm/DebugInfo/*" },
    },
    dependencies = { "llvm-build-rules", "llvm-binaryformat", "llvm-object", "llvm-targetparser", "llvm-support" },
    pre_build = function(ctx)
        local llvm_mod = ctx.load_rule("llvm-build-rules", "llvm")
        llvm_mod.prepare(ctx, {
            target = "LLVMDebugInfoDWARF",
            subdir = "lib/DebugInfo/DWARF",
            headers = { "llvm/DebugInfo/DWARF" },
            dep_libs = { { dep = "llvm-object", lib = "LLVMObject" }, { dep = "llvm-binaryformat", lib = "LLVMBinaryFormat" }, { dep = "llvm-targetparser", lib = "LLVMTargetParser" }, { dep = "llvm-support", lib = "LLVMSupport" } },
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

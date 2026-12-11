-- llvm-debuginfocodeview 19.1.7 -- atomic LLVM component port (LLVMDebugInfoCodeView).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "llvm-debuginfocodeview",
    version = "19.1.7",
    license = "Apache-2.0 WITH LLVM-exception",
    homepage = "https://llvm.org",
    description = "LLVM DebugInfoCodeView library (Windows CodeView debug info parser/emitter)",
    source = {
        url = "https://github.com/llvm/llvm-project/releases/download/llvmorg-19.1.7/llvm-19.1.7.src.tar.xz",
        strip = 1,
        extract_paths = { "*/lib/DebugInfo/CodeView/*", "*/include/llvm/DebugInfo/CodeView/*", "*/include/llvm/DebugInfo/*" },
    },
    dependencies = { "llvm-build-rules", "llvm-support", "llvm-debuginfomsf" },
    pre_build = function(ctx)
        local llvm_mod = ctx.load_rule("llvm-build-rules", "llvm")
        llvm_mod.prepare(ctx, {
            target = "LLVMDebugInfoCodeView",
            subdir = "lib/DebugInfo/CodeView",
            headers = { "llvm/DebugInfo/CodeView" },
            dep_libs = { { dep = "llvm-debuginfomsf", lib = "LLVMDebugInfoMSF" }, { dep = "llvm-support", lib = "LLVMSupport" } },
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

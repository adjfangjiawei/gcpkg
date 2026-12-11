-- llvm-symbolize 19.1.7 -- atomic LLVM component port (LLVMSymbolize).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "llvm/symbolize",
    version = "19.1.7",
    license = "Apache-2.0 WITH LLVM-exception",
    homepage = "https://llvm.org",
    description = "LLVM Symbolize library (address-to-source-location stack trace symbolizer)",
    source = {
        url = "https://github.com/llvm/llvm-project/releases/download/llvmorg-19.1.7/llvm-19.1.7.src.tar.xz",
        strip = 1,
        extract_paths = { "*/lib/DebugInfo/Symbolize/*", "*/include/llvm/DebugInfo/*" },
    },
    dependencies = { "llvm/build-rules", "llvm/debuginfodwarf", "llvm/object", "llvm/demangle", "llvm/support" },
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

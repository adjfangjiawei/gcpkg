-- llvm-debuginfomsf 19.1.7 -- atomic LLVM component port (LLVMDebugInfoMSF).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "llvm/debuginfomsf",
    version = "19.1.7",
    license = "Apache-2.0 WITH LLVM-exception",
    homepage = "https://llvm.org",
    description = "LLVM DebugInfoMSF library (Microsoft Multi-Stream Format PDB container reader/writer)",
    source = {
        url = "https://github.com/llvm/llvm-project/releases/download/llvmorg-19.1.7/llvm-19.1.7.src.tar.xz",
        strip = 1,
        extract_paths = { "*/lib/DebugInfo/MSF/*", "*/include/llvm/DebugInfo/MSF/*" },
    },
    dependencies = { "llvm/build-rules", "llvm/support" },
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

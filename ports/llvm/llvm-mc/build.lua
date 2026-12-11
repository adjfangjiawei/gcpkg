-- llvm-mc 19.1.7 -- atomic LLVM component port (LLVMMC).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "llvm-mc",
    version = "19.1.7",
    license = "Apache-2.0 WITH LLVM-exception",
    homepage = "https://llvm.org",
    description = "LLVM MC (Machine Code) assembler, streamer, and object emission core library",
    source = {
        url = "https://github.com/llvm/llvm-project/releases/download/llvmorg-19.1.7/llvm-19.1.7.src.tar.xz",
        strip = 1,
        extract_paths = { "*/lib/MC/*", "*/include/llvm/MC/*", "*/include/llvm/IR/*", "*/include/llvm/DebugInfo/*" },
    },
    dependencies = { "llvm-build-rules", "llvm-binaryformat", "llvm-targetparser", "llvm-debuginfocodeview", "llvm-support" },
    pre_build = function(ctx)
        local llvm_mod = ctx.load_rule("llvm-build-rules", "llvm")
        llvm_mod.prepare(ctx, {
            target = "LLVMMC",
            subdir = "lib/MC",
            headers = { "llvm/MC" },
            dep_libs = { { dep = "llvm-binaryformat", lib = "LLVMBinaryFormat" }, { dep = "llvm-targetparser", lib = "LLVMTargetParser" }, { dep = "llvm-debuginfocodeview", lib = "LLVMDebugInfoCodeView" }, { dep = "llvm-support", lib = "LLVMSupport" } },
            exclude_sources = {  },
            is_support = false,
            system_libs = {  },
        })
    end,
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "LLVMMC" },
        link_flags = {},
        binaries = {},
    },
}

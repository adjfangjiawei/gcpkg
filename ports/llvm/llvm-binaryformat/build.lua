-- llvm-binaryformat 19.1.7 -- atomic LLVM component port (LLVMBinaryFormat).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "llvm-binaryformat",
    version = "19.1.7",
    license = "Apache-2.0 WITH LLVM-exception",
    homepage = "https://llvm.org",
    description = "LLVM BinaryFormat library (ELF, MachO, COFF, DWARF, Wasm, DXContainer, MsgPack definitions)",
    source = {
        url = "https://github.com/llvm/llvm-project/releases/download/llvmorg-19.1.7/llvm-19.1.7.src.tar.xz",
        strip = 1,
        extract_paths = { "*/lib/BinaryFormat/*", "*/include/llvm/BinaryFormat/*" },
    },
    dependencies = { "llvm-build-rules", "llvm-support", "llvm-targetparser" },
    pre_build = function(ctx)
        local llvm_mod = ctx.load_rule("llvm-build-rules", "llvm")
        llvm_mod.prepare(ctx, {
            target = "LLVMBinaryFormat",
            subdir = "lib/BinaryFormat",
            headers = { "llvm/BinaryFormat" },
            dep_libs = { { dep = "llvm-targetparser", lib = "LLVMTargetParser" }, { dep = "llvm-support", lib = "LLVMSupport" } },
            exclude_sources = {  },
            is_support = false,
            system_libs = {  },
        })
    end,
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "LLVMBinaryFormat" },
        link_flags = {},
        binaries = {},
    },
}

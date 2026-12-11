-- llvm-object 19.1.7 -- atomic LLVM component port (LLVMObject).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "llvm/object",
    version = "19.1.7",
    license = "Apache-2.0 WITH LLVM-exception",
    homepage = "https://llvm.org",
    description = "LLVM Object library (ELF, MachO, COFF, Archive, Wasm binary object file reader)",
    source = {
        url = "https://github.com/llvm/llvm-project/releases/download/llvmorg-19.1.7/llvm-19.1.7.src.tar.xz",
        strip = 1,
        extract_paths = { "*/lib/Object/*", "*/include/llvm/Object/*", "*/include/llvm/IR/*", "*/include/llvm/Bitcode/*" },
    },
    dependencies = { "llvm/build-rules", "llvm/binaryformat", "llvm/bitstream", "llvm/mc", "llvm/targetparser", "llvm/textapi", "llvm/support" },
    pre_build = function(ctx)
        local llvm_mod = ctx.load_rule("llvm/build-rules", "llvm")
        llvm_mod.prepare(ctx, {
            target = "LLVMObject",
            subdir = "lib/Object",
            headers = { "llvm/Object" },
            dep_libs = { { dep = "llvm/binaryformat", lib = "LLVMBinaryFormat" }, { dep = "llvm/bitstream", lib = "LLVMBitstreamReader" }, { dep = "llvm/mc", lib = "LLVMMC" }, { dep = "llvm/targetparser", lib = "LLVMTargetParser" }, { dep = "llvm/textapi", lib = "LLVMTextAPI" }, { dep = "llvm/support", lib = "LLVMSupport" } },
            exclude_sources = {  },
            is_support = false,
            system_libs = {  },
        })
    end,
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "LLVMObject" },
        link_flags = {},
        binaries = {},
    },
}

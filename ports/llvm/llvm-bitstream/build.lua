-- llvm-bitstream 19.1.7 -- atomic LLVM component port (LLVMBitstreamReader).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "llvm-bitstream",
    version = "19.1.7",
    license = "Apache-2.0 WITH LLVM-exception",
    homepage = "https://llvm.org",
    description = "LLVM BitstreamReader library (generic LLVM bitstream container decoder)",
    source = {
        url = "https://github.com/llvm/llvm-project/releases/download/llvmorg-19.1.7/llvm-19.1.7.src.tar.xz",
        strip = 1,
        extract_paths = { "*/lib/Bitstream/*", "*/include/llvm/Bitstream/*" },
    },
    dependencies = { "llvm-build-rules", "llvm-support" },
    pre_build = function(ctx)
        local llvm_mod = ctx.load_rule("llvm-build-rules", "llvm")
        llvm_mod.prepare(ctx, {
            target = "LLVMBitstreamReader",
            subdir = "lib/Bitstream/Reader",
            headers = { "llvm/Bitstream" },
            dep_libs = { { dep = "llvm-support", lib = "LLVMSupport" } },
            exclude_sources = {  },
            is_support = false,
            system_libs = {  },
        })
    end,
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "LLVMBitstreamReader" },
        link_flags = {},
        binaries = {},
    },
}

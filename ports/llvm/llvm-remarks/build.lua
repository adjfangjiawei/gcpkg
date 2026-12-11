-- llvm-remarks 19.1.7 -- atomic LLVM component port (LLVMRemarks).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "llvm-remarks",
    version = "19.1.7",
    license = "Apache-2.0 WITH LLVM-exception",
    homepage = "https://llvm.org",
    description = "LLVM Remarks serialization/parsing library (YAML and Bitstream optimization remarks)",
    source = {
        url = "https://github.com/llvm/llvm-project/releases/download/llvmorg-19.1.7/llvm-19.1.7.src.tar.xz",
        strip = 1,
        extract_paths = { "*/lib/Remarks/*", "*/include/llvm/Remarks/*" },
    },
    dependencies = { "llvm-build-rules", "llvm-bitstream", "llvm-support" },
    pre_build = function(ctx)
        local llvm_mod = ctx.load_rule("llvm-build-rules", "llvm")
        llvm_mod.prepare(ctx, {
            target = "LLVMRemarks",
            subdir = "lib/Remarks",
            headers = { "llvm/Remarks" },
            dep_libs = { { dep = "llvm-bitstream", lib = "LLVMBitstreamReader" }, { dep = "llvm-support", lib = "LLVMSupport" } },
            exclude_sources = { "RemarkLinker.cpp" },
            is_support = false,
            system_libs = {  },
        })
    end,
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "LLVMRemarks" },
        link_flags = {},
        binaries = {},
    },
}

-- llvm-textapi 19.1.7 -- atomic LLVM component port (LLVMTextAPI).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "llvm-textapi",
    version = "19.1.7",
    license = "Apache-2.0 WITH LLVM-exception",
    homepage = "https://llvm.org",
    description = "LLVM TextAPI library (Apple TBD text-based stub file reader/writer)",
    source = {
        url = "https://github.com/llvm/llvm-project/releases/download/llvmorg-19.1.7/llvm-19.1.7.src.tar.xz",
        strip = 1,
        extract_paths = { "*/lib/TextAPI/*", "*/include/llvm/TextAPI/*" },
    },
    dependencies = { "llvm-build-rules", "llvm-binaryformat", "llvm-targetparser", "llvm-support" },
    pre_build = function(ctx)
        local llvm_mod = ctx.load_rule("llvm-build-rules", "llvm")
        llvm_mod.prepare(ctx, {
            target = "LLVMTextAPI",
            subdir = "lib/TextAPI",
            headers = { "llvm/TextAPI" },
            dep_libs = { { dep = "llvm-binaryformat", lib = "LLVMBinaryFormat" }, { dep = "llvm-targetparser", lib = "LLVMTargetParser" }, { dep = "llvm-support", lib = "LLVMSupport" } },
            exclude_sources = {  },
            is_support = false,
            system_libs = {  },
        })
    end,
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "LLVMTextAPI" },
        link_flags = {},
        binaries = {},
    },
}

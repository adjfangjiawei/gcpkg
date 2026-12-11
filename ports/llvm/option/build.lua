-- llvm-option 19.1.7 -- atomic LLVM component port (LLVMOption).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "llvm/option",
    version = "19.1.7",
    license = "Apache-2.0 WITH LLVM-exception",
    homepage = "https://llvm.org",
    description = "LLVM Option library (GCC/Clang-compatible CLI option parsing framework)",
    source = {
        url = "https://github.com/llvm/llvm-project/releases/download/llvmorg-19.1.7/llvm-19.1.7.src.tar.xz",
        strip = 1,
        extract_paths = { "*/lib/Option/*", "*/include/llvm/Option/*" },
    },
    dependencies = { "llvm/build-rules", "llvm/support" },
    pre_build = function(ctx)
        local llvm_mod = ctx.load_rule("llvm/build-rules", "llvm")
        llvm_mod.prepare(ctx, {
            target = "LLVMOption",
            subdir = "lib/Option",
            headers = { "llvm/Option" },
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
        libs = { "LLVMOption" },
        link_flags = {},
        binaries = {},
    },
}

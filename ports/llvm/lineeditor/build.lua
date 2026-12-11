-- llvm-lineeditor 19.1.7 -- atomic LLVM component port (LLVMLineEditor).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "llvm/lineeditor",
    version = "19.1.7",
    license = "Apache-2.0 WITH LLVM-exception",
    homepage = "https://llvm.org",
    description = "LLVM LineEditor interactive REPL line-editing library",
    source = {
        url = "https://github.com/llvm/llvm-project/releases/download/llvmorg-19.1.7/llvm-19.1.7.src.tar.xz",
        strip = 1,
        extract_paths = { "*/lib/LineEditor/*", "*/include/llvm/LineEditor/*" },
    },
    dependencies = { "llvm/build-rules", "llvm/support" },
    pre_build = function(ctx)
        local llvm_mod = ctx.load_rule("llvm/build-rules", "llvm")
        llvm_mod.prepare(ctx, {
            target = "LLVMLineEditor",
            subdir = "lib/LineEditor",
            headers = { "llvm/LineEditor" },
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
        libs = { "LLVMLineEditor" },
        link_flags = {},
        binaries = {},
    },
}

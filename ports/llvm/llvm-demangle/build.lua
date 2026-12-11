-- llvm-demangle 19.1.7 -- atomic LLVM component port (LLVMDemangle).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "llvm-demangle",
    version = "19.1.7",
    license = "Apache-2.0 WITH LLVM-exception",
    homepage = "https://llvm.org",
    description = "LLVM C++/Itanium/Microsoft/Rust/DLang symbol demangling library (atomic, zero dependencies)",
    source = {
        url = "https://github.com/llvm/llvm-project/releases/download/llvmorg-19.1.7/llvm-19.1.7.src.tar.xz",
        strip = 1,
        extract_paths = { "*/lib/Demangle/*", "*/include/llvm/Demangle/*" },
    },
    dependencies = { "llvm-build-rules" },
    pre_build = function(ctx)
        local llvm_mod = ctx.load_rule("llvm-build-rules", "llvm")
        llvm_mod.prepare(ctx, {
            target = "LLVMDemangle",
            subdir = "lib/Demangle",
            headers = { "llvm/Demangle" },
            dep_libs = {  },
            exclude_sources = {  },
            is_support = false,
            system_libs = {  },
        })
    end,
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "LLVMDemangle" },
        link_flags = {},
        binaries = {},
    },
}

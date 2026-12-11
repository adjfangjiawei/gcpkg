-- llvm-support 19.1.7 -- atomic LLVM component port (LLVMSupport).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "llvm/support",
    version = "19.1.7",
    license = "Apache-2.0 WITH LLVM-exception",
    homepage = "https://llvm.org",
    description = "LLVM Support & ADT foundational C++ library (SmallVector, StringRef, JSON, CommandLine, FileSystem, ThreadPool)",
    source = {
        url = "https://github.com/llvm/llvm-project/releases/download/llvmorg-19.1.7/llvm-19.1.7.src.tar.xz",
        strip = 1,
        extract_paths = { "*/lib/Support/*", "*/include/llvm/ADT/*", "*/include/llvm/Support/*", "*/include/llvm/Config/*", "*/include/llvm/Demangle/*", "*/include/llvm/TargetParser/*", "*/include/llvm/BinaryFormat/*", "*/include/llvm-c/*" },
    },
    dependencies = { "llvm/build-rules", "llvm/demangle" },
    pre_build = function(ctx)
        local llvm_mod = ctx.load_rule("llvm/build-rules", "llvm")
        llvm_mod.prepare(ctx, {
            target = "LLVMSupport",
            subdir = "lib/Support",
            headers = { "llvm/ADT", "llvm/Support", "llvm-c" },
            dep_libs = { { dep = "llvm/demangle", lib = "LLVMDemangle" }, { dep = "zlib--madler", lib = "z" }, { dep = "zstd--facebook", lib = "zstd" } },
            exclude_sources = { "Z3Solver.cpp", "AutoConvert.cpp" },
            is_support = true,
            system_libs = { "pthread", "dl", "m" },
        })
    end,
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "LLVMSupport" },
        link_flags = { "-lpthread", "-ldl", "-lm" },
        binaries = {},
    },
}

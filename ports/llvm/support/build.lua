-- llvm-support 19.1.7 -- atomic LLVM component port (LLVMSupport).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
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

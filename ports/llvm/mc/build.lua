-- llvm-mc 19.1.7 -- atomic LLVM component port (LLVMMC).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    pre_build = function(ctx)
        local llvm_mod = ctx.load_rule("llvm/build-rules", "llvm")
        llvm_mod.prepare(ctx, {
            target = "LLVMMC",
            subdir = "lib/MC",
            headers = { "llvm/MC" },
            dep_libs = { { dep = "llvm/binaryformat", lib = "LLVMBinaryFormat" }, { dep = "llvm/targetparser", lib = "LLVMTargetParser" }, { dep = "llvm/debuginfocodeview", lib = "LLVMDebugInfoCodeView" }, { dep = "llvm/support", lib = "LLVMSupport" } },
            exclude_sources = {  },
            is_support = false,
            system_libs = {  },
        })
    end,
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "LLVMMC" },
        link_flags = {},
        binaries = {},
    },
}

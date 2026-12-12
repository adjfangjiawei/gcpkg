-- llvm-object 19.1.7 -- atomic LLVM component port (LLVMObject).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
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

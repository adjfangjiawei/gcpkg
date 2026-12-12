-- llvm-binaryformat 19.1.7 -- atomic LLVM component port (LLVMBinaryFormat).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    pre_build = function(ctx)
        local llvm_mod = ctx.load_rule("llvm/build-rules", "llvm")
        llvm_mod.prepare(ctx, {
            target = "LLVMBinaryFormat",
            subdir = "lib/BinaryFormat",
            headers = { "llvm/BinaryFormat" },
            dep_libs = { { dep = "llvm/targetparser", lib = "LLVMTargetParser" }, { dep = "llvm/support", lib = "LLVMSupport" } },
            exclude_sources = {  },
            is_support = false,
            system_libs = {  },
        })
    end,
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "LLVMBinaryFormat" },
        link_flags = {},
        binaries = {},
    },
}

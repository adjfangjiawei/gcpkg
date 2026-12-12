-- llvm-textapi 19.1.7 -- atomic LLVM component port (LLVMTextAPI).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    pre_build = function(ctx)
        local llvm_mod = ctx.load_rule("llvm/build-rules", "llvm")
        llvm_mod.prepare(ctx, {
            target = "LLVMTextAPI",
            subdir = "lib/TextAPI",
            headers = { "llvm/TextAPI" },
            dep_libs = { { dep = "llvm/binaryformat", lib = "LLVMBinaryFormat" }, { dep = "llvm/targetparser", lib = "LLVMTargetParser" }, { dep = "llvm/support", lib = "LLVMSupport" } },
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

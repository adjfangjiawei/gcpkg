-- llvm-remarks 19.1.7 -- atomic LLVM component port (LLVMRemarks).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    pre_build = function(ctx)
        local llvm_mod = ctx.load_rule("llvm/build-rules", "llvm")
        llvm_mod.prepare(ctx, {
            target = "LLVMRemarks",
            subdir = "lib/Remarks",
            headers = { "llvm/Remarks" },
            dep_libs = { { dep = "llvm/bitstream", lib = "LLVMBitstreamReader" }, { dep = "llvm/support", lib = "LLVMSupport" } },
            exclude_sources = { "RemarkLinker.cpp" },
            is_support = false,
            system_libs = {  },
        })
    end,
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "LLVMRemarks" },
        link_flags = {},
        binaries = {},
    },
}

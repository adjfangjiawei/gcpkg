-- llvm-bitstream 19.1.7 -- atomic LLVM component port (LLVMBitstreamReader).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    pre_build = function(ctx)
        local llvm_mod = ctx.load_rule("llvm/build-rules", "llvm")
        llvm_mod.prepare(ctx, {
            target = "LLVMBitstreamReader",
            subdir = "lib/Bitstream/Reader",
            headers = { "llvm/Bitstream" },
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
        libs = { "LLVMBitstreamReader" },
        link_flags = {},
        binaries = {},
    },
}

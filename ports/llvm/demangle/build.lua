-- llvm-demangle 19.1.7 -- atomic LLVM component port (LLVMDemangle).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    pre_build = function(ctx)
        local llvm_mod = ctx.load_rule("llvm/build-rules", "llvm")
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

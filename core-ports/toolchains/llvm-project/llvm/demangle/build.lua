-- Pure build procedure for llvm-project/llvm/demangle (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    pre_build = function(ctx)
        local llvm_mod = ctx.load_rule("toolchains/llvm-project/build-rules", "llvm")
        llvm_mod.prepare(ctx, {
            target = "LLVMDemangle",
            subdir = "lib/Demangle",
            headers = { "llvm/Demangle" },
            dep_libs = {  },
            system_libs = {  },
        })
    end,
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "LLVMDemangle" },
        link_flags = {  },
        binaries = {},
    },
}

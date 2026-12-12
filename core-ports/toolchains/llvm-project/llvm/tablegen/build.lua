-- Pure build procedure for llvm-project/llvm/tablegen (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    pre_build = function(ctx)
        local llvm_mod = ctx.load_rule("toolchains/llvm-project/build-rules", "llvm")
        llvm_mod.prepare(ctx, {
            target = "LLVMTableGen",
            subdir = "lib/TableGen",
            headers = { "llvm/TableGen" },
            dep_libs = { { dep = "toolchains/llvm-project/llvm/support", lib = "LLVMSupport" } },
            system_libs = {  },
        })
    end,
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "LLVMTableGen" },
        link_flags = {  },
        binaries = {},
    },
}

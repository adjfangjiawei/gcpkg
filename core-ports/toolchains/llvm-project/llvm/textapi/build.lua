-- Pure build procedure for llvm-project/llvm/textapi (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    pre_build = function(ctx)
        local llvm_mod = ctx.load_rule("toolchains/llvm-project/build-rules", "llvm")
        llvm_mod.prepare(ctx, {
            target = "LLVMTextAPI",
            subdir = "lib/TextAPI",
            headers = { "llvm/TextAPI" },
            dep_libs = { { dep = "toolchains/llvm-project/llvm/binaryformat", lib = "LLVMBinaryFormat" }, { dep = "toolchains/llvm-project/llvm/targetparser", lib = "LLVMTargetParser" }, { dep = "toolchains/llvm-project/llvm/support", lib = "LLVMSupport" } },
            system_libs = {  },
        })
    end,
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "LLVMTextAPI" },
        link_flags = {  },
        binaries = {},
    },
}

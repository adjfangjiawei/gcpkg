-- Pure build procedure for llvm-project/compiler-rt/builtins (upstream monorepo path: compiler-rt/lib/builtins).
-- All static metadata, source extract_paths, and explicit dependencies live in features.yaml.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        generator = "Ninja",
        subdir = "compiler-rt/lib/builtins",
        defines = {
            COMPILER_RT_BUILD_BUILTINS = "ON",
        },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "clang_rt.builtins" },
        binaries = {  },
    },
}

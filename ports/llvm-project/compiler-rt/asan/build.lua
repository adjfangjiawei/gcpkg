-- Pure build procedure for llvm-project/compiler-rt/asan (upstream monorepo path: compiler-rt/lib/asan).
-- All static metadata, source extract_paths, and explicit dependencies live in features.yaml.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        generator = "Ninja",
        subdir = "compiler-rt",
        defines = {
            COMPILER_RT_BUILD_SANITIZERS = "ON",
        },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "clang_rt.asan" },
        binaries = {  },
    },
}

-- Pure build procedure for llvm-project/openmp (upstream monorepo path: openmp).
-- All static metadata, source extract_paths, and explicit dependencies live in features.yaml.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        generator = "Ninja",
        subdir = "openmp",
        defines = {
            OPENMP_ENABLE_LIBOMPTARGET = "OFF",
        },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "omp" },
        binaries = {  },
    },
}

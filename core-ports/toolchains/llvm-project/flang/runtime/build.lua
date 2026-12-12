-- Pure build procedure for llvm-project/flang/runtime (upstream monorepo path: flang/runtime).
-- All static metadata, source extract_paths, and explicit dependencies live in features.yaml.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        generator = "Ninja",
        subdir = "flang/runtime",
        defines = {

        },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "FortranRuntime", "FortranDecimal" },
        binaries = {  },
    },
}

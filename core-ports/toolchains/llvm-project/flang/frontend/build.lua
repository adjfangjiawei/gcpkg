-- Pure build procedure for llvm-project/flang/frontend (upstream monorepo path: flang/lib).
-- All static metadata, source extract_paths, and explicit dependencies live in features.yaml.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        generator = "Ninja",
        subdir = "flang",
        defines = {
            FLANG_INCLUDE_TESTS = "OFF",
        },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "flangFrontend", "FortranLower", "FortranSemantics", "FortranParser" },
        binaries = {  },
    },
}

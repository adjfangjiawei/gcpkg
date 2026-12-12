-- Pure build procedure for llvm-project/mlir/conversion (upstream monorepo path: mlir/lib/Conversion).
-- All static metadata, source extract_paths, and explicit dependencies live in features.yaml.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        generator = "Ninja",
        subdir = "mlir",
        defines = {
            MLIR_INCLUDE_TESTS = "OFF",
        },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "MLIRTargetLLVMIRExport" },
        binaries = {  },
    },
}

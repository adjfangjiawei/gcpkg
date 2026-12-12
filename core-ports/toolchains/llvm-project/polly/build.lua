-- Pure build procedure for llvm-project/polly (upstream monorepo path: polly).
-- All static metadata, source extract_paths, and explicit dependencies live in features.yaml.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        generator = "Ninja",
        subdir = "polly",
        defines = {
            POLLY_ENABLE_GPGPU_CODEGEN = "OFF",
        },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "Polly", "PollyISL" },
        binaries = {  },
    },
}

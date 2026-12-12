-- Pure build procedure for llvm-project/lld/cli (upstream monorepo path: lld/tools/lld).
-- All static metadata, source extract_paths, and explicit dependencies live in features.yaml.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        generator = "Ninja",
        subdir = "lld",
        defines = {

        },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {  },
        binaries = { "@PREFIX@/bin" },
    },
}

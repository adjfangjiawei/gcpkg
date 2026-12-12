-- Pure build procedure for llvm-project/lldb/liblldb (upstream monorepo path: lldb/source).
-- All static metadata, source extract_paths, and explicit dependencies live in features.yaml.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        generator = "Ninja",
        subdir = "lldb",
        defines = {
            LLDB_INCLUDE_TESTS = "OFF",
        },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "lldb" },
        binaries = {  },
    },
}

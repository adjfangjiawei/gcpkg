-- Pure build procedure for wyhash--wangyi-fudan (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = {
            { src = "wyhash.h", dst = "wyhash.h" },
            { src = "wyhash32.h", dst = "wyhash32.h" },
        },
        include = "wyhash.h",
        cxx = false,
        flags = { "-std=c11" },
        cmake_package = "wyhash",
        cmake_target = "wyhash::wyhash",
        pc_name = "wyhash",
        license_files = { "LICENSE" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {},
        binaries = {},
    },
}

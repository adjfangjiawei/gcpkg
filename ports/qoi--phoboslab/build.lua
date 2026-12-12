-- Pure build procedure for qoi--phoboslab (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "qoi.h", dst = "qoi.h" } },
        include = "qoi.h",
        cxx = false,
        flags = { "-std=c11" },
        cmake_package = "qoi",
        cmake_target = "qoi::qoi",
        pc_name = "qoi",
        license_files = { "LICENSE" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {},
        binaries = {},
    },
}

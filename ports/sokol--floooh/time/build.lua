-- Pure build procedure for sokol--floooh/time (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "sokol_time.h", dst = "sokol_time.h" } },
        include = "sokol_time.h",
        cxx = false,
        cmake_package = "sokol_time",
        cmake_target = "sokol::time",
        pc_name = "sokol-time",
        license_files = { "LICENSE" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {},
        binaries = {},
    },
}

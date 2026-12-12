-- Pure build procedure for sokol--floooh/log (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "sokol_log.h", dst = "sokol_log.h" } },
        include = "sokol_log.h",
        cxx = false,
        cmake_package = "sokol_log",
        cmake_target = "sokol::log",
        pc_name = "sokol-log",
        license_files = { "LICENSE" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {},
        binaries = {},
    },
}

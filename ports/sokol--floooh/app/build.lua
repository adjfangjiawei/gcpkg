-- Pure build procedure for sokol--floooh/app (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "sokol_app.h", dst = "sokol_app.h" } },
        include = "sokol_app.h",
        cxx = false,
        cmake_package = "sokol_app",
        cmake_target = "sokol::app",
        pc_name = "sokol-app",
        license_files = { "LICENSE" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {},
        binaries = {},
    },
}

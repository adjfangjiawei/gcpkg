-- Pure build procedure for sokol--floooh/args (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "sokol_args.h", dst = "sokol_args.h" } },
        include = "sokol_args.h",
        cxx = false,
        cmake_package = "sokol_args",
        cmake_target = "sokol::args",
        pc_name = "sokol-args",
        license_files = { "LICENSE" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {},
        binaries = {},
    },
}

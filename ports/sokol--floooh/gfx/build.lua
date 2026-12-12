-- Pure build procedure for sokol--floooh/gfx (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "sokol_gfx.h", dst = "sokol_gfx.h" } },
        include = "sokol_gfx.h",
        cxx = false,
        cmake_package = "sokol_gfx",
        cmake_target = "sokol::gfx",
        pc_name = "sokol-gfx",
        license_files = { "LICENSE" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {},
        binaries = {},
    },
}

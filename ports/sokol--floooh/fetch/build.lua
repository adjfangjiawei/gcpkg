-- Pure build procedure for sokol--floooh/fetch (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "sokol_fetch.h", dst = "sokol_fetch.h" } },
        include = "sokol_fetch.h",
        cxx = false,
        cmake_package = "sokol_fetch",
        cmake_target = "sokol::fetch",
        pc_name = "sokol-fetch",
        license_files = { "LICENSE" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {},
        binaries = {},
    },
}

-- Pure build procedure for stb--nothings/rect-pack (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "stb_rect_pack.h", dst = "stb_rect_pack.h" } },
        include = "stb_rect_pack.h",
        cxx = false,
        cmake_package = "stb_rect_pack",
        cmake_target = "stb::rect_pack",
        pc_name = "stb-rect-pack",
        license_files = { "LICENSE" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {},
        binaries = {},
    },
}

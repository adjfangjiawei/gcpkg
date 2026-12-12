-- Pure build procedure for earcut-hpp--mapbox (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "include/mapbox", dst = "mapbox" } },
        include = "mapbox/earcut.hpp",
        cxx = true,
        cmake_package = "earcut_hpp",
        cmake_target = "earcut_hpp::earcut_hpp",
        pc_name = "earcut-hpp",
        license_files = { "LICENSE" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {},
        binaries = {},
    },
}

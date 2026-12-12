-- Pure build procedure for argh--adishavit (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "argh.h", dst = "argh.h" } },
        include = "argh.h",
        cxx = true,
        cmake_package = "argh",
        cmake_target = "argh",
        pc_name = "argh",
        license_files = { "LICENSE" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {},
        binaries = {},
    },
}

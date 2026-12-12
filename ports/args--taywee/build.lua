-- Pure build procedure for args--taywee (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "args.hxx", dst = "args.hxx" } },
        include = "args.hxx",
        cxx = true,
        cmake_package = "args",
        cmake_target = "taywee::args",
        pc_name = "args",
        license_files = { "LICENSE" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {},
        binaries = {},
    },
}

-- Pure build procedure for termcolor--ikalnytskyi (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "include/termcolor", dst = "termcolor" } },
        include = "termcolor/termcolor.hpp",
        prelude = { "cstdint" },
        cxx = true,
        cmake_package = "termcolor",
        cmake_target = "termcolor::termcolor",
        pc_name = "termcolor",
        license_files = { "LICENSE" },
    },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = {}, binaries = {} },
}

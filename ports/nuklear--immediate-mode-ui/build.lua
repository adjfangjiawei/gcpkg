-- Pure build procedure for nuklear--immediate-mode-ui (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "nuklear.h", dst = "nuklear.h" } },
        include = "nuklear.h",
        cxx = false,
        cmake_package = "nuklear",
        cmake_target = "nuklear::nuklear",
        pc_name = "nuklear",
        license_files = { "LICENSE" },
    },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = {}, binaries = {} },
}

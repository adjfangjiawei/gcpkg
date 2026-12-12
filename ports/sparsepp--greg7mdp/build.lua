-- Pure build procedure for sparsepp--greg7mdp (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "sparsepp", dst = "sparsepp" } },
        include = "sparsepp/spp.h",
        cxx = true,
        cmake_package = "sparsepp",
        cmake_target = "sparsepp::sparsepp",
        pc_name = "sparsepp",
        license_files = { "LICENSE" },
    },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = {}, binaries = {} },
}

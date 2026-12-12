-- Pure build procedure for glaze--stephenberry (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "include/glaze", dst = "glaze" } },
        include = "glaze/glaze.hpp",
        cxx = true,
        cmake_package = "glaze",
        cmake_target = "glaze::glaze",
        pc_name = "glaze",
        license_files = { "LICENSE" },
    },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = {}, binaries = {} },
}

-- Pure build procedure for csv2--p-ranav (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "include/csv2", dst = "csv2" } },
        include = "csv2/reader.hpp",
        cxx = true,
        cmake_package = "csv2",
        cmake_target = "csv2::csv2",
        pc_name = "csv2",
        license_files = { "LICENSE", "LICENSE.mio" },
    },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = {}, binaries = {} },
}

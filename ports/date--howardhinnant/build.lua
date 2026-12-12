-- Pure build procedure for date--howardhinnant (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "include/date", dst = "date" } },
        include = "date/date.h",
        cxx = true,
        cmake_package = "date",
        cmake_target = "date::date",
        pc_name = "date",
        license_files = { "LICENSE.txt" },
    },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = {}, binaries = {} },
}

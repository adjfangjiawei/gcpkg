-- Pure build procedure for ut--boost-ext (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "include/boost/ut.hpp", dst = "boost/ut.hpp" } },
        include = "boost/ut.hpp",
        cxx = true,
        cmake_package = "ut",
        cmake_target = "Boost::ut",
        pc_name = "ut",
        license_files = { "LICENSE.md" },
    },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = {}, binaries = {} },
}

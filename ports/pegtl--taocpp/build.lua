-- Pure build procedure for pegtl--taocpp (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "include/tao", dst = "tao" } },
        include = "tao/pegtl.hpp",
        cxx = true,
        cmake_package = "pegtl",
        cmake_target = "taocpp::pegtl",
        pc_name = "pegtl",
        license_files = { "LICENSE_1_0.txt" },
    },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = {}, binaries = {} },
}

-- Pure build procedure for expected-lite--martinmoene (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "include/nonstd", dst = "nonstd" } },
        include = "nonstd/expected.hpp",
        cxx = true,
        cmake_package = "expected-lite",
        cmake_target = "nonstd::expected-lite",
        pc_name = "expected-lite",
        license_files = { "LICENSE.txt" },
    },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = {}, binaries = {} },
}

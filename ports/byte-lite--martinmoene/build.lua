-- Pure build procedure for byte-lite--martinmoene (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "include/nonstd", dst = "nonstd" } },
        include = "nonstd/byte.hpp",
        cxx = true,
        cmake_package = "byte-lite",
        cmake_target = "nonstd::byte-lite",
        pc_name = "byte-lite",
        license_files = { "LICENSE.txt" },
    },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = {}, binaries = {} },
}

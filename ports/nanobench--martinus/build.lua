-- Pure build procedure for nanobench--martinus (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "src/include/nanobench.h", dst = "nanobench.h" } },
        include = "nanobench.h",
        cxx = true,
        cmake_package = "nanobench",
        cmake_target = "nanobench::nanobench",
        pc_name = "nanobench",
        license_files = { "LICENSE" },
    },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = {}, binaries = {} },
}

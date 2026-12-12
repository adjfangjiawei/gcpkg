-- Pure build procedure for cli11--cliutils (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "include/CLI", dst = "CLI" } },
        include = "CLI/CLI.hpp",
        cxx = true,
        cmake_package = "CLI11",
        cmake_target = "CLI11::CLI11",
        pc_name = "CLI11",
        license_files = { "LICENSE" },
    },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = {}, binaries = {} },
}

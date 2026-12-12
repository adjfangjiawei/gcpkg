-- Pure build procedure for jsoncons--danielaparker (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = {
            { src = "include/jsoncons", dst = "jsoncons" },
            { src = "include/jsoncons_ext", dst = "jsoncons_ext" },
        },
        include = "jsoncons/json.hpp",
        cxx = true,
        cmake_package = "jsoncons",
        cmake_target = "jsoncons",
        pc_name = "jsoncons",
        license_files = { "LICENSE" },
    },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = {}, binaries = {} },
}

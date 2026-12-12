-- Pure build procedure for maddy--progsource (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "include/maddy", dst = "maddy" } },
        include = "maddy/parser.h",
        cxx = true,
        cmake_package = "maddy",
        cmake_target = "maddy::maddy",
        pc_name = "maddy",
        license_files = { "LICENSE" },
    },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = {}, binaries = {} },
}

-- Pure build procedure for jsmn--zserge (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "jsmn.h", dst = "jsmn.h" } },
        include = "jsmn.h",
        cxx = false,
        flags = { "-std=c11" },
        cmake_package = "jsmn",
        cmake_target = "jsmn::jsmn",
        pc_name = "jsmn",
        license_files = { "LICENSE" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = {},
        binaries = {},
    },
}

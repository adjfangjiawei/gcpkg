-- Pure build procedure for lmdbxx--hoytech (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "lmdb++.h", dst = "lmdb++.h" } },
        include = "lmdb++.h",
        cxx = true,
        cmake_package = "lmdbxx",
        cmake_target = "lmdbxx::lmdbxx",
        pc_name = "lmdbxx",
        license_files = { "UNLICENSE" },
    },
    exports = { includes = { "@PREFIX@/include" }, libdirs = { "@LIBDIR@" }, libs = {}, binaries = {} },
}

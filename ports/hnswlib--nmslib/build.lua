-- hnswlib 0.8.0 -- header-only C/C++ library port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "hnswlib", dst = "hnswlib" } },
        include = "hnswlib/hnswlib.h",
        cxx = true,
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}

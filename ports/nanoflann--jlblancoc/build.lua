-- nanoflann 1.6.3 -- header-only C/C++ library port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "include/nanoflann.hpp", dst = "nanoflann.hpp" } },
        include = "nanoflann.hpp",
        cxx = true,
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}

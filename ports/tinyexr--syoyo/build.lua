-- tinyexr 1.0.9 -- header-only C/C++ library port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "tinyexr.h" }, { src = "deps/miniz/miniz.h" } },
        include = "tinyexr.h",
        cxx = true,
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}

-- parson 1.5.3 -- header-only C/C++ library port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "parson.h" }, { src = "parson.c" } },
        include = "parson.h",
        cxx = false,
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}

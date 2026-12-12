-- jsmn 1.1.0 -- header-only C/C++ library port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "jsmn.h" } },
        include = "jsmn.h",
        cxx = false,
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}

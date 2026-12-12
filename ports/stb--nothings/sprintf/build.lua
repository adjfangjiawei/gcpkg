-- stb-sprintf 4e9b368 -- atomic header component port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "deprecated/stb_sprintf.h", dst = "stb_sprintf.h" } },
        include = "stb_sprintf.h",
        cxx = false,
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}

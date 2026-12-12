-- micro-ecc 1.1 -- header-only C/C++ library port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "uECC.h" }, { src = "uECC.c" }, { src = "types.h" }, { src = "curve-specific.inc" }, { src = "uECC_vli.h" } },
        include = "uECC.h",
        cxx = false,
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}

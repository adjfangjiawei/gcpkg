-- implot 0.16 -- header-only C/C++ library port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "implot.h" }, { src = "implot_internal.h" }, { src = "implot.cpp" }, { src = "implot_items.cpp" } },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}

-- backward-cpp 1.6 -- header-only C/C++ library port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "backward.hpp" } },
        include = "backward.hpp",
        cxx = true,
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}

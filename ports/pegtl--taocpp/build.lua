-- pegtl 3.2.8 -- header-only C++17 Parsing Expression Grammar Template Library.
local recipe = require("gcpkg.recipe")

return recipe.header {
    header = {
        headers = { { src = "include/tao", dst = "tao" } },
        include = "tao/pegtl.hpp",
        cxx = true,
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}

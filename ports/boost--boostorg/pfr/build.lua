-- boost-pfr 1.87.0 -- atomic header component port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "boost--boostorg/pfr",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/pfr/",
    description = "Boost.PFR C++14 precise and flat reflection for aggregates (atomic)",
    source = {
        url = "https://codeload.github.com/boostorg/pfr/tar.gz/refs/tags/boost-1.87.0",
        strip = 1,
    },
    dependencies = {  },
    header = {
        headers = { { src = "include/boost", dst = "boost" } },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}

-- boost-mp11 1.87.0 -- atomic header component port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "boost--boostorg/mp11",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/mp11/",
    description = "Boost.MP11 C++11 metaprogramming library (atomic)",
    source = {
        url = "https://codeload.github.com/boostorg/mp11/tar.gz/refs/tags/boost-1.87.0",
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

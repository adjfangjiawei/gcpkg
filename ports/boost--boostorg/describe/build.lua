-- boost-describe 1.87.0 -- atomic header component port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "boost--boostorg/describe",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/describe/",
    description = "Boost.Describe C++14 reflection for structs and enums (atomic)",
    source = {
        url = "https://codeload.github.com/boostorg/describe/tar.gz/refs/tags/boost-1.87.0",
        strip = 1,
    },
    dependencies = { "boost--boostorg/mp11" },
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

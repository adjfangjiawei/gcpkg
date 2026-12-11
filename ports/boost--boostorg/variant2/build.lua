-- boost-variant2 1.87.0 -- atomic header component port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "boost--boostorg/variant2",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/variant2/",
    description = "Boost.Variant2 never-valueless C++14 variant (atomic)",
    source = {
        url = "https://codeload.github.com/boostorg/variant2/tar.gz/refs/tags/boost-1.87.0",
        strip = 1,
    },
    dependencies = { "boost--boostorg/assert", "boost--boostorg/config", "boost--boostorg/mp11" },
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

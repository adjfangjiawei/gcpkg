-- boost-scope 1.87.0 -- atomic header component port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "boost--boostorg/scope",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/scope/",
    description = "Boost.Scope scope guards and unique_resource utilities (atomic)",
    source = {
        url = "https://codeload.github.com/boostorg/scope/tar.gz/refs/tags/boost-1.87.0",
        strip = 1,
    },
    dependencies = { "boost--boostorg/assert", "boost--boostorg/config", "boost--boostorg/core" },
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

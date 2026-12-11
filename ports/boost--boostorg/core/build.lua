-- boost-core 1.87.0 -- atomic header component port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "boost--boostorg/core",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/core/",
    description = "Boost.Core foundational C++ utilities (atomic)",
    source = {
        url = "https://codeload.github.com/boostorg/core/tar.gz/refs/tags/boost-1.87.0",
        strip = 1,
    },
    dependencies = { "boost--boostorg/assert", "boost--boostorg/config", "boost--boostorg/static-assert", "boost--boostorg/throw-exception" },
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

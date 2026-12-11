-- boost-assert 1.87.0 -- atomic header component port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "boost--boostorg/assert",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/assert/",
    description = "Boost.Assert customizable assertion and source_location utilities (atomic)",
    source = {
        url = "https://codeload.github.com/boostorg/assert/tar.gz/refs/tags/boost-1.87.0",
        strip = 1,
    },
    dependencies = { "boost--boostorg/config" },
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

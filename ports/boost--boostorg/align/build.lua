-- boost-align 1.87.0 -- atomic header component port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "boost--boostorg/align",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/align/",
    description = "Boost.Align memory alignment functions, allocators, and traits (atomic)",
    source = {
        url = "https://codeload.github.com/boostorg/align/tar.gz/refs/tags/boost-1.87.0",
        strip = 1,
    },
    dependencies = { "boost--boostorg/assert", "boost--boostorg/config", "boost--boostorg/core", "boost--boostorg/static-assert" },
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

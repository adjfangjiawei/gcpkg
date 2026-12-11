-- boost-endian 1.87.0 -- atomic header component port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "boost--boostorg/endian",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/endian/",
    description = "Boost.Endian byte-order conversion and endian-specific integer types (atomic)",
    source = {
        url = "https://codeload.github.com/boostorg/endian/tar.gz/refs/tags/boost-1.87.0",
        strip = 1,
    },
    dependencies = { "boost--boostorg/config", "boost--boostorg/core" },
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

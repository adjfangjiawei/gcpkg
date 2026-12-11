-- boost-throw-exception 1.87.0 -- atomic header component port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "boost--boostorg/throw-exception",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/throw_exception/",
    description = "Boost.ThrowException uniform exception throwing infrastructure (atomic)",
    source = {
        url = "https://codeload.github.com/boostorg/throw_exception/tar.gz/refs/tags/boost-1.87.0",
        strip = 1,
    },
    dependencies = { "boost--boostorg/assert", "boost--boostorg/config" },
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

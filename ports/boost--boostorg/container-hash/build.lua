-- boost-container-hash 1.87.0 -- atomic header component port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "boost--boostorg/container-hash",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/container_hash/",
    description = "Boost.ContainerHash extensible hash function framework (atomic)",
    source = {
        url = "https://codeload.github.com/boostorg/container_hash/tar.gz/refs/tags/boost-1.87.0",
        strip = 1,
    },
    dependencies = { "boost--boostorg/config", "boost--boostorg/describe", "boost--boostorg/mp11" },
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

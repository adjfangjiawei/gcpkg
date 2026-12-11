-- boost-config 1.87.0 -- atomic header component port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "boost--boostorg/config",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/config/",
    description = "Boost.Config compiler/platform configuration headers (atomic)",
    source = {
        url = "https://codeload.github.com/boostorg/config/tar.gz/refs/tags/boost-1.87.0",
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

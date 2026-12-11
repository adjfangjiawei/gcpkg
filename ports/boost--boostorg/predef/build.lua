-- boost-predef 1.87.0 -- atomic header component port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "boost--boostorg/predef",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/predef/",
    description = "Boost.Predef architecture, OS, and compiler detection macros (atomic)",
    source = {
        url = "https://codeload.github.com/boostorg/predef/tar.gz/refs/tags/boost-1.87.0",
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

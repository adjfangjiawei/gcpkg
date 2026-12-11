-- boost-preprocessor 1.87.0 -- atomic header component port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "boost--boostorg/preprocessor",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/preprocessor/",
    description = "Boost.Preprocessor metaprogramming macros (atomic)",
    source = {
        url = "https://codeload.github.com/boostorg/preprocessor/tar.gz/refs/tags/boost-1.87.0",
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

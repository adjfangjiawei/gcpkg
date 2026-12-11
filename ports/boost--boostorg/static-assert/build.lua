-- boost-static-assert 1.87.0 -- atomic header component port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "boost--boostorg/static-assert",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/static_assert/",
    description = "Boost.StaticAssert compile-time assertions (atomic)",
    source = {
        url = "https://codeload.github.com/boostorg/static_assert/tar.gz/refs/tags/boost-1.87.0",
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

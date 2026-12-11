-- boost-regex 1.87.0 -- atomic header component port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "boost--boostorg/regex",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/regex/",
    description = "Boost.Regex standalone header-only regular expression library (atomic)",
    source = {
        url = "https://codeload.github.com/boostorg/regex/tar.gz/refs/tags/boost-1.87.0",
        strip = 1,
    },
    dependencies = { "boost--boostorg/assert", "boost--boostorg/config", "boost--boostorg/predef", "boost--boostorg/throw-exception" },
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

-- boost-system 1.87.0 -- atomic header component port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "boost--boostorg/system",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/system/",
    description = "Boost.System extensible error_code, error_condition, and result<T,E> (atomic)",
    source = {
        url = "https://codeload.github.com/boostorg/system/tar.gz/refs/tags/boost-1.87.0",
        strip = 1,
    },
    dependencies = { "boost--boostorg/assert", "boost--boostorg/config", "boost--boostorg/throw-exception", "boost--boostorg/variant2" },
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

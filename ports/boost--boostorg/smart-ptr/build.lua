-- boost-smart-ptr 1.87.0 -- atomic header component port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "boost--boostorg/smart-ptr",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/smart_ptr/",
    description = "Boost.SmartPtr smart pointer classes (shared_ptr, intrusive_ptr, local_shared_ptr) (atomic)",
    source = {
        url = "https://codeload.github.com/boostorg/smart_ptr/tar.gz/refs/tags/boost-1.87.0",
        strip = 1,
    },
    dependencies = { "boost--boostorg/assert", "boost--boostorg/config", "boost--boostorg/core", "boost--boostorg/throw-exception" },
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

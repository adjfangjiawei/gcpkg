-- boost-intrusive 1.87.0 -- atomic header component port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "boost-intrusive",
    version = "1.87.0",
    license = "BSL-1.0",
    homepage = "https://www.boost.org/libs/intrusive/",
    description = "Boost.Intrusive intrusive containers (list, slist, set, rbtree, hashtable) (atomic)",
    source = {
        url = "https://codeload.github.com/boostorg/intrusive/tar.gz/refs/tags/boost-1.87.0",
        strip = 1,
    },
    dependencies = { "boost-assert", "boost-config", "boost-core", "boost-static-assert" },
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

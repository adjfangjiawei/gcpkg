-- hnswlib 0.8.0 -- header-only C/C++ library port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "hnswlib--nmslib",
    version = "0.8.0",
    license = "Apache-2.0",
    homepage = "https://github.com/nmslib/hnswlib",
    description = "Header-only C++/Python library for fast approximate nearest neighbor vector search",
    source = {
        url = "https://codeload.github.com/nmslib/hnswlib/tar.gz/refs/tags/v0.8.0",
        strip = 1,
    },
    dependencies = {  },
    header = {
        headers = { { src = "hnswlib", dst = "hnswlib" } },
        include = "hnswlib/hnswlib.h",
        cxx = true,
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}

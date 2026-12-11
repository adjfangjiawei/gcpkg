-- nanoflann 1.6.3 -- header-only C/C++ library port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "nanoflann--jlblancoc",
    version = "1.6.3",
    license = "BSD-3-Clause",
    homepage = "https://github.com/jlblancoc/nanoflann",
    description = "Header-only C++11 library for building KD-Trees for nearest-neighbor search",
    source = {
        url = "https://codeload.github.com/jlblancoc/nanoflann/tar.gz/refs/tags/v1.6.3",
        strip = 1,
    },
    dependencies = {  },
    header = {
        headers = { { src = "include/nanoflann.hpp", dst = "nanoflann.hpp" } },
        include = "nanoflann.hpp",
        cxx = true,
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}

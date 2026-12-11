-- earcut-hpp 2.2.4 -- header-only C/C++ library port.
local recipe = require("gcpkg.recipe")

return recipe.header {
    name = "earcut-hpp--mapbox",
    version = "2.2.4",
    license = "ISC",
    homepage = "https://github.com/mapbox/earcut.hpp",
    description = "Fast header-only C++ polygon triangulation library",
    source = {
        url = "https://codeload.github.com/mapbox/earcut.hpp/tar.gz/refs/tags/v2.2.4",
        strip = 1,
    },
    dependencies = {  },
    header = {
        headers = { { src = "include/mapbox", dst = "mapbox" } },
        include = "mapbox/earcut.hpp",
        cxx = true,
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = {},
        libs = {},
        binaries = {},
    },
}

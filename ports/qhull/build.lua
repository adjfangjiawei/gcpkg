-- qhull 2020.2 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "qhull",
    version = "2020.2",
    license = "Qhull",
    homepage = "http://www.qhull.org",
    description = "Computational geometry library for convex hulls, Delaunay triangulations, and Voronoi diagrams",
    source = {
        url = "https://codeload.github.com/qhull/qhull/tar.gz/refs/tags/v8.0.2",
        strip = 1,
    },
    dependencies = {  },
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "qhullstatic_r", "qhullcpp" },
        binaries = {},
    },
}

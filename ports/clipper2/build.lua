-- clipper2 1.5.2 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "clipper2",
    version = "1.5.2",
    license = "BSL-1.0",
    homepage = "https://github.com/AngusJohnson/Clipper2",
    description = "Polygon clipping, offsetting, and boolean operations library in C++",
    source = {
        url = "https://codeload.github.com/AngusJohnson/Clipper2/tar.gz/refs/tags/Clipper2_1.5.2",
        strip = 1,
    },
    dependencies = {  },
    cmake = { source = "CPP", defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "Clipper2" },
        binaries = {},
    },
}

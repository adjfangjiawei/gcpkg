-- clipper2-core 1.5.2 -- atomic Clipper2 2D polygon clipping & offsetting C++ library.
local recipe = require("gcpkg.recipe")
return recipe.cmake {
    name = "clipper2-core",
    version = "1.5.2",
    license = "BSL-1.0",
    homepage = "https://github.com/AngusJohnson/Clipper2",
    description = "Atomic Clipper2 2D polygon clipping and offsetting library (without Z variant)",
    source = {
        url = "https://codeload.github.com/AngusJohnson/Clipper2/tar.gz/refs/tags/Clipper2_1.5.2",
        strip = 1,
    },
    dependencies = {},
    cmake = { source = "CPP", generator = "Ninja", defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "Clipper2" },
        binaries = {},
    },
}

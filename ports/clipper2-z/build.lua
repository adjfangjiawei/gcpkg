-- clipper2-z 1.5.2 -- atomic Clipper2 2.5D Z-coordinate polygon clipping C++ library.
local recipe = require("gcpkg.recipe")
return recipe.cmake {
    name = "clipper2-z",
    version = "1.5.2",
    license = "BSL-1.0",
    homepage = "https://github.com/AngusJohnson/Clipper2",
    description = "Atomic Clipper2Z polygon clipping library with per-vertex Z payload support",
    source = {
        url = "https://codeload.github.com/AngusJohnson/Clipper2/tar.gz/refs/tags/Clipper2_1.5.2",
        strip = 1,
    },
    dependencies = {},
    cmake = { source = "CPP", generator = "Ninja", defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "Clipper2Z" },
        defines = { "USINGZ" },
        binaries = {},
    },
}

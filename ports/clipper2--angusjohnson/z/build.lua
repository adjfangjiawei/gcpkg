-- clipper2-z 1.5.2 -- atomic Clipper2 2.5D Z-coordinate polygon clipping C++ library.
local recipe = require("gcpkg.recipe")
return recipe.cmake {
    cmake = { source = "CPP", generator = "Ninja", defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "Clipper2Z" },
        defines = { "USINGZ" },
        binaries = {},
    },
}

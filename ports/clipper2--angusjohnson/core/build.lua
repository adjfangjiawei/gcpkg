-- clipper2-core 1.5.2 -- atomic Clipper2 2D polygon clipping & offsetting C++ library.
local recipe = require("gcpkg.recipe")
return recipe.cmake {
    cmake = { source = "CPP", generator = "Ninja", defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "Clipper2" },
        binaries = {},
    },
}

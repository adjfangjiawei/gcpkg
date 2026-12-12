-- plutovg 0.0.13 -- standalone 2D vector graphics library in C (atomic dependency of lunasvg).
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/plutovg" },
        libdirs = { "@LIBDIR@" },
        libs = { "plutovg" },
        binaries = {},
    },
}

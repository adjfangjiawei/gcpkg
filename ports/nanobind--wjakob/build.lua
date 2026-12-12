-- nanobind 2.5.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/nanobind/include" },
        libdirs = { "@LIBDIR@" },
        libs = {},
        binaries = {},
    },
}

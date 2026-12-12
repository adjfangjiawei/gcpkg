-- enet 1.3.18 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@", "@LIBDIR@/static" },
        libs = { "enet" },
        binaries = {},
    },
}

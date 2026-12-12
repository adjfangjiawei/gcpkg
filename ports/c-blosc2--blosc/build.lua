-- c-blosc2 2.17.1 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "blosc2" },
        link_flags = { "-lpthread", "-lm" },
        binaries = {},
    },
}

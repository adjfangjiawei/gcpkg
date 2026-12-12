-- iniparser 4.2.6 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/iniparser" },
        libdirs = { "@LIBDIR@" },
        libs = { "iniparser" },
        binaries = {},
    },
}

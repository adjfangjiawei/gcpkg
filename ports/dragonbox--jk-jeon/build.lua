-- dragonbox 1.1.3 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/dragonbox-1.1.3" },
        libdirs = { "@LIBDIR@" },
        libs = { "dragonbox_to_chars" },
        binaries = {},
    },
}

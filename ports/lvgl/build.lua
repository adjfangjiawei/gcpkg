-- LVGL 9.2.2 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/lvgl" },
        libdirs = { "@LIBDIR@" },
        libs = { "lvgl" },
        binaries = {},
    },
}

-- libinih r58 -- atomic pure-C .INI parser library (ini.h + libinih, no C++ INIReader).
local recipe = require("gcpkg.recipe")

return recipe.meson {
    meson = {
        options = { with_INIReader = "false", distro_install = "true" },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "inih" },
        binaries = {},
    },
}

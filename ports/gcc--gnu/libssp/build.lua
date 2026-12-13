-- gcc--gnu/libssp 14.2.0 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    autotools = {
        configure_args = { "--disable-dependency-tracking", "--disable-multilib" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "ssp" },
    },
}

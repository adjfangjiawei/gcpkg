-- snowcrash--apiaryio 1.0.10 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    autotools = {
        configure_args = { "--disable-dependency-tracking" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "snowcrash" },
        binaries = { "@PREFIX@/bin" },
    },
}

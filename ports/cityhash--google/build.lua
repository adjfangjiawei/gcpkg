-- cityhash master -- family of fast non-cryptographic hash functions for strings by Google.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    autotools = { args = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "cityhash" },
    },
}

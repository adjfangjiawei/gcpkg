-- mxml 4.0.3 -- Mini-XML lightweight XML parsing C library.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    autotools = { args = {} },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/libmxml4" },
        libdirs = { "@LIBDIR@" },
        libs = { "mxml4" },
    },
}

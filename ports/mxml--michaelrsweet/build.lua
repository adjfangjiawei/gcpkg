-- mxml 4.0.3 -- Mini-XML lightweight XML parsing C library.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    name = "mxml--michaelrsweet",
    version = "4.0.3",
    license = "Apache-2.0",
    homepage = "https://www.msweet.org/mxml/",
    description = "Tiny XML library for reading and writing XML files in C",
    source = {
        url = "https://github.com/michaelrsweet/mxml/releases/download/v4.0.3/mxml-4.0.3.tar.gz",
        strip = 1,
    },
    dependencies = {},
    autotools = { args = {} },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/libmxml4" },
        libdirs = { "@LIBDIR@" },
        libs = { "mxml4" },
    },
}

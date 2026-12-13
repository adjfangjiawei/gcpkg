-- ruby 3.4.2 -- Ruby programming language interpreter built from source.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    autotools = { args = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "ruby" },
        binaries = { "@PREFIX@/bin" },
    },
}

-- glpk 5.0 -- GNU Linear Programming Kit (pure C, Clang static).
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    autotools = {
        configure_args = { "--disable-dependency-tracking", "--with-gmp" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "glpk" },
        binaries = { "@PREFIX@/bin" },
        link_flags = { "-lm" },
    },
}

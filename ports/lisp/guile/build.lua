-- lisp/guile 3.0.10 -- GNU Guile Scheme interpreter & embeddable C library.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    autotools = {
        configure_args = { "--disable-dependency-tracking", "--disable-error-on-warning" },
    },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/guile/3.0" },
        libdirs = { "@LIBDIR@" },
        libs = { "guile-3.0" },
        binaries = { "@PREFIX@/bin" },
        link_flags = { "-lpthread", "-ldl", "-lm" },
    },
}

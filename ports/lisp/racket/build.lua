-- lisp/racket 9.3 -- Racket programming language (Lisp/Scheme family).
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    autotools = {
        source = "racket/src",
        configure_args = { "--enable-csdefault" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        binaries = { "@PREFIX@/bin" },
    },
}

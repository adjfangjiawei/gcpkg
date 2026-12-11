-- lisp/racket 9.3 -- Racket programming language (Lisp/Scheme family).
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    name = "lisp/racket",
    version = "9.3",
    license = "Apache-2.0 OR MIT",
    homepage = "https://racket-lang.org",
    description = "Racket general-purpose language-oriented Lisp/Scheme platform",
    abi_surface = "tool",
    source = {
        url = "https://codeload.github.com/racket/racket/tar.gz/refs/tags/v9.3",
        strip = 1,
    },
    dependencies = { "zlib--madler", "libffi" },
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

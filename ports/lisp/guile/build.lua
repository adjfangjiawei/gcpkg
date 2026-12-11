-- lisp/guile 3.0.10 -- GNU Guile Scheme interpreter & embeddable C library.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    name = "lisp/guile",
    version = "3.0.10",
    license = "LGPL-3.0-or-later",
    homepage = "https://www.gnu.org/software/guile/",
    description = "GNU Guile Scheme implementation and embeddable C extension library",
    abi_surface = "c",
    source = {
        url = "https://ftp.gnu.org/gnu/guile/guile-3.0.10.tar.xz",
        strip = 1,
    },
    dependencies = { "gmp--gmplib", "bdwgc--ivmai/gc", "libffi", "libunistring--gnu" },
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

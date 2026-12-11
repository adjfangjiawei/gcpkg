-- giac--geogebra 2.1.0-1 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    name = "giac--geogebra",
    version = "2.1.0-1",
    license = "GPL-3.0-or-later",
    homepage = "https://www-fourier.univ-grenoble-alpes.fr/~parisse/giac.html",
    description = "Giac / Xcas general-purpose computer algebra system C++ library and CLI",

    source = {
        url = "https://www-fourier.univ-grenoble-alpes.fr/~parisse/debian/dists/stable/main/source/giac_2.1.0-1.tar.gz",
        strip = 1,
    },
    dependencies = { "gmp--gmplib", "mpfr--gnu", "ntl--libntl", "gsl--gnu", "zlib--madler" },

    autotools = {
        configure_args = { "--disable-dependency-tracking", "--disable-gui", "--disable-ao", "--disable-micropy", "--disable-quickjs" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "giac" },
        binaries = { "@PREFIX@/bin" },
        link_flags = { "-lpthread", "-ldl", "-lm" },
    },
}

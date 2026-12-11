-- ecl--embeddable-common-lisp 24.5.10-8e454fb -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    name = "ecl--embeddable-common-lisp",
    version = "24.5.10-8e454fb",
    license = "LGPL-2.1-or-later",
    homepage = "https://ecl.common-lisp.dev",
    description = "Embeddable Common Lisp (ECL / libecl) embeddable Common Lisp implementation",
    abi_surface = "c",
    source = {
        url = "https://gitlab.com/embeddable-common-lisp/ecl/-/archive/8e454fbc28b9/ecl-8e454fbc28b9.tar.gz",
        strip = 1,
    },
    dependencies = { "gmp--gmplib", "bdwgc--ivmai/gc" },

    autotools = {
        configure_args = { "--enable-boehm=system", "--enable-gmp=system", "--with-dffi=no" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "ecl" },
        binaries = { "@PREFIX@/bin" },
        link_flags = { "-lpthread", "-ldl", "-lm" },
    },
}

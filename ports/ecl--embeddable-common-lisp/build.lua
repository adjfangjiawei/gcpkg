-- ecl--embeddable-common-lisp 24.5.10-8e454fb -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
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

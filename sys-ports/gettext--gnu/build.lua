-- gettext--gnu 0.26 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    autotools = {
        configure_args = { "--disable-dependency-tracking", "--disable-java", "--disable-csharp", "--disable-openmp", "--without-emacs", "--without-git", "--disable-curses" },
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "intl" },
        binaries = { "@PREFIX@/bin" },
    },
}

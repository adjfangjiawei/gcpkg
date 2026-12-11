-- gettext--gnu 0.26 -- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    name = "gettext--gnu",
    version = "0.26",
    license = "GPL-3.0-or-later",
    homepage = "https://www.gnu.org/software/gettext/",
    description = "GNU gettext internationalization and localization tools and libintl runtime",
    abi_surface = "c",
    source = {
        url = "https://ftp.gnu.org/pub/gnu/gettext/gettext-0.26.tar.xz",
        strip = 1,
    },
    dependencies = { "libxml2--gnome" },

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

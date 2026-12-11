-- autoconf 2.72 -- self-contained GNU build tool port.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    name = "autoconf--gnu",
    version = "2.72",
    license = "GPL-3.0-or-later",
    homepage = "https://www.gnu.org/software/autoconf/",
    description = "GNU Autoconf extensible M4 macro package for producing configure scripts",
    source = {
        url = "https://ftp.gnu.org/gnu/autoconf/autoconf-2.72.tar.xz",
        strip = 1,
    },
    dependencies = { "m4--gnu" },
    autotools = { args = {} },
    exports = { binaries = { "@PREFIX@/bin" } },
}

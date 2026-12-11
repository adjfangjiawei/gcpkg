-- libtool 2.5.4 -- self-contained GNU build tool port.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    name = "libtool--gnu",
    version = "2.5.4",
    license = "GPL-2.0-or-later",
    homepage = "https://www.gnu.org/software/libtool/",
    description = "GNU Libtool generic library support script",
    source = {
        url = "https://ftp.gnu.org/gnu/libtool/libtool-2.5.4.tar.xz",
        strip = 1,
    },
    dependencies = { "m4--gnu", "autoconf--gnu", "automake--gnu" },
    autotools = { args = {} },
    exports = { binaries = { "@PREFIX@/bin" } },
}

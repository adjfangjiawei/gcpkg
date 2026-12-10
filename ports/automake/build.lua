-- automake 1.17 -- self-contained GNU build tool port.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    name = "automake",
    version = "1.17",
    license = "GPL-2.0-or-later",
    homepage = "https://www.gnu.org/software/automake/",
    description = "GNU Automake tool for automatically generating Makefile.in files",
    source = {
        url = "https://ftp.gnu.org/gnu/automake/automake-1.17.tar.xz",
        strip = 1,
    },
    dependencies = { "autoconf" },
    autotools = { args = {} },
    exports = { binaries = { "@PREFIX@/bin" } },
}

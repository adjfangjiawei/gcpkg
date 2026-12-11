-- gawk 5.3.1 -- self-contained GNU build tool port.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    name = "gawk--gnu",
    version = "5.3.1",
    license = "GPL-3.0-or-later",
    homepage = "https://www.gnu.org/software/gawk/",
    description = "GNU AWK pattern scanning and text processing language",
    source = {
        url = "https://ftp.gnu.org/gnu/gawk/gawk-5.3.1.tar.xz",
        strip = 1,
    },
    dependencies = {  },
    autotools = { args = {} },
    exports = { binaries = { "@PREFIX@/bin" } },
}

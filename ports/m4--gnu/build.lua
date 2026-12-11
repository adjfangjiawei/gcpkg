-- m4 1.4.19 -- self-contained build/codegen tool port.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    name = "m4--gnu",
    version = "1.4.19",
    license = "GPL-3.0-or-later",
    homepage = "https://www.gnu.org/software/m4/",
    description = "GNU implementation of the traditional Unix macro processor",
    source = {
        url = "https://ftp.gnu.org/gnu/m4/m4-1.4.19.tar.xz",
        strip = 1,
    },
    dependencies = {  },
    autotools = { args = {} },
    exports = { binaries = { "@PREFIX@/bin" } },
}

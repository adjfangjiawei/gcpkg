-- bison 3.8.2 -- self-contained build/codegen tool port.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    name = "bison--gnu",
    version = "3.8.2",
    license = "GPL-3.0-or-later",
    homepage = "https://www.gnu.org/software/bison/",
    description = "GNU general-purpose parser generator (yacc-compatible)",
    source = {
        url = "https://ftp.gnu.org/gnu/bison/bison-3.8.2.tar.xz",
        strip = 1,
    },
    dependencies = { "m4--gnu" },
    autotools = { args = {} },
    exports = { binaries = { "@PREFIX@/bin" } },
}

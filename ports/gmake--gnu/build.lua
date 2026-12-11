-- gmake 4.4.1 -- self-contained build/codegen tool port.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    name = "gmake--gnu",
    version = "4.4.1",
    license = "GPL-3.0-or-later",
    homepage = "https://www.gnu.org/software/make/",
    description = "GNU Make build automation tool port",
    source = {
        url = "https://ftp.gnu.org/gnu/make/make-4.4.1.tar.gz",
        strip = 1,
    },
    dependencies = {  },
    autotools = { args = {} },
    exports = { binaries = { "@PREFIX@/bin" } },
}

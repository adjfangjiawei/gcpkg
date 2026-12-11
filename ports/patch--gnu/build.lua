-- patch 2.7.6 -- self-contained GNU build tool port.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    name = "patch--gnu",
    version = "2.7.6",
    license = "GPL-3.0-or-later",
    homepage = "https://savannah.gnu.org/projects/patch/",
    description = "GNU Patch utility for applying diff files to source trees",
    source = {
        url = "https://ftp.gnu.org/gnu/patch/patch-2.7.6.tar.xz",
        strip = 1,
    },
    dependencies = {  },
    autotools = { args = {} },
    exports = { binaries = { "@PREFIX@/bin" } },
}

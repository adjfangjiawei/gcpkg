-- autotools-suite 1.0.0 -- umbrella meta-port aggregating atomic component ports.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "autotools-suite--gnu",
    version = "1.0.0",
    license = "GPL-3.0-or-later",
    homepage = "https://www.gnu.org/software/autoconf/",
    description = "Self-contained GNU Autotools build suite (m4, autoconf, automake, libtool, pkgconf, gmake)",
    dependencies = {  },
}

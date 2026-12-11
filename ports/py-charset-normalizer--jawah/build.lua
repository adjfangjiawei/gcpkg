-- py-charset-normalizer 3.4.1 -- Python package port managed by gcpkg.
local recipe = require("gcpkg.recipe")

return recipe.python {
    name = "py-charset-normalizer--jawah",
    version = "3.4.1",
    license = "MIT",
    homepage = "https://charset-normalizer.readthedocs.io",
    description = "Universal character encoding detector for Python",
    source = {
        url = "https://codeload.github.com/jawah/charset_normalizer/tar.gz/refs/tags/3.4.1",
        strip = 1,
    },
    dependencies = {  },
    python = {
        mode = "pip",
        args = {},
    },
    exports = {
        binaries = { "@PREFIX@/bin" },
    },
}

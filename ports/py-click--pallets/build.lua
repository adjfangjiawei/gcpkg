-- py-click 8.1.8 -- Python package port managed by gcpkg.
local recipe = require("gcpkg.recipe")

return recipe.python {
    name = "py-click--pallets",
    version = "8.1.8",
    license = "BSD-3-Clause",
    homepage = "https://palletsprojects.com/p/click/",
    description = "Composable command line interface toolkit for Python",
    source = {
        url = "https://codeload.github.com/pallets/click/tar.gz/refs/tags/8.1.8",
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

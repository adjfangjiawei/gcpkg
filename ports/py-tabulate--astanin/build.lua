-- py-tabulate 0.9.0 -- Python package port managed by gcpkg.
local recipe = require("gcpkg.recipe")

return recipe.python {
    name = "py-tabulate--astanin",
    version = "0.9.0",
    license = "MIT",
    homepage = "https://github.com/astanin/python-tabulate",
    description = "Pretty-print tabular data in Python",
    source = {
        url = "https://codeload.github.com/astanin/python-tabulate/tar.gz/refs/tags/v0.9.0",
        strip = 1,
    },
    dependencies = {  },
    python = {
        mode = "pip",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

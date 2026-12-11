-- py-wheel 0.45.1 -- Python package port managed by gcpkg.
local recipe = require("gcpkg.recipe")

return recipe.python {
    name = "py-wheel--pypa",
    version = "0.45.1",
    license = "MIT",
    homepage = "https://wheel.readthedocs.io",
    description = "Built-package format for Python",
    source = {
        url = "https://codeload.github.com/pypa/wheel/tar.gz/refs/tags/0.45.1",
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

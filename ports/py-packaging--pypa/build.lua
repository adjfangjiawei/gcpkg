-- py-packaging 24.2 -- Python package port managed by gcpkg.
local recipe = require("gcpkg.recipe")

return recipe.python {
    name = "py-packaging--pypa",
    version = "24.2",
    license = "Apache-2.0 OR BSD-2-Clause",
    homepage = "https://packaging.pypa.io",
    description = "Core utilities for Python packages (versions, specifiers, tags)",
    source = {
        url = "https://codeload.github.com/pypa/packaging/tar.gz/refs/tags/24.2",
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

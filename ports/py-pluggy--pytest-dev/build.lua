-- py-pluggy 1.5.0 -- Python package port managed by gcpkg.
local recipe = require("gcpkg.recipe")

return recipe.python {
    name = "py-pluggy--pytest-dev",
    version = "1.5.0",
    license = "MIT",
    homepage = "https://pluggy.readthedocs.io",
    description = "Plugin and hook calling mechanisms for Python",
    source = {
        url = "https://codeload.github.com/pytest-dev/pluggy/tar.gz/refs/tags/1.5.0",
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

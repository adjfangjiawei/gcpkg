-- py-six 1.17.0 -- Python package port managed by gcpkg.
local recipe = require("gcpkg.recipe")

return recipe.python {
    name = "py-six--benjaminp",
    version = "1.17.0",
    license = "MIT",
    homepage = "https://six.readthedocs.io",
    description = "Python 2 and 3 compatibility utilities",
    source = {
        url = "https://codeload.github.com/benjaminp/six/tar.gz/refs/tags/1.17.0",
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

-- py-coverage 7.6.12 -- Python package port managed by gcpkg.
local recipe = require("gcpkg.recipe")

return recipe.python {
    name = "py-coverage--nedbat",
    version = "7.6.12",
    license = "Apache-2.0",
    homepage = "https://coverage.readthedocs.io",
    description = "Code coverage measurement for Python",
    source = {
        url = "https://codeload.github.com/nedbat/coveragepy/tar.gz/refs/tags/7.6.12",
        strip = 1,
    },
    dependencies = {  },
    python = {
        mode = "pip",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

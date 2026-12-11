-- py-certifi 2025.1.31 -- Python package port managed by gcpkg.
local recipe = require("gcpkg.recipe")

return recipe.python {
    name = "py-certifi--certifi",
    version = "2025.01.31",
    license = "MPL-2.0",
    homepage = "https://github.com/certifi/python-certifi",
    description = "Mozilla curated root CA bundle for Python",
    source = {
        url = "https://codeload.github.com/certifi/python-certifi/tar.gz/refs/tags/2025.01.31",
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

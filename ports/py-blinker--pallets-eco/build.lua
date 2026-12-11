-- py-blinker 1.9.0 -- Python package port managed by gcpkg.
local recipe = require("gcpkg.recipe")

return recipe.python {
    name = "py-blinker--pallets-eco",
    version = "1.9.0",
    license = "MIT",
    homepage = "https://blinker.readthedocs.io",
    description = "Fast, simple object-to-object and broadcast signaling for Python",
    source = {
        url = "https://codeload.github.com/pallets-eco/blinker/tar.gz/refs/tags/1.9.0",
        strip = 1,
    },
    dependencies = {  },
    python = {
        mode = "pip",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

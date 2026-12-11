-- py-black 25.1.0 -- Python package port managed by gcpkg.
local recipe = require("gcpkg.recipe")

return recipe.python {
    name = "py-black--psf",
    version = "25.1.0",
    license = "MIT",
    homepage = "https://black.readthedocs.io",
    description = "Uncompromising Python code formatter",
    source = {
        url = "https://codeload.github.com/psf/black/tar.gz/refs/tags/25.1.0",
        strip = 1,
    },
    dependencies = { "py-click--pallets", "py-packaging--pypa" },
    python = {
        mode = "pip",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

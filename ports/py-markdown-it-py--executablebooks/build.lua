-- py-markdown-it-py 3.0.0 -- Python package port managed by gcpkg.
local recipe = require("gcpkg.recipe")

return recipe.python {
    name = "py-markdown-it-py--executablebooks",
    version = "3.0.0",
    license = "MIT",
    homepage = "https://markdown-it-py.readthedocs.io",
    description = "Markdown parser done right in Python",
    source = {
        url = "https://codeload.github.com/executablebooks/markdown-it-py/tar.gz/refs/tags/v3.0.0",
        strip = 1,
    },
    dependencies = { "py-mdurl--executablebooks" },
    python = {
        mode = "pip",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

-- py-mdurl 0.1.2 -- Python package port managed by gcpkg.
local recipe = require("gcpkg.recipe")

return recipe.python {
    name = "py-mdurl--executablebooks",
    version = "0.1.2",
    license = "MIT",
    homepage = "https://github.com/executablebooks/mdurl",
    description = "Markdown URL utilities for Python",
    source = {
        url = "https://codeload.github.com/executablebooks/mdurl/tar.gz/refs/tags/0.1.2",
        strip = 1,
    },
    dependencies = {  },
    python = {
        mode = "pip",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

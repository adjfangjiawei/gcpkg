-- py-colorama 0.4.6 -- Python package port managed by gcpkg.
local recipe = require("gcpkg.recipe")

return recipe.python {
    name = "py-colorama--tartley",
    version = "0.4.6",
    license = "BSD-3-Clause",
    homepage = "https://github.com/tartley/colorama",
    description = "Simple cross-platform colored terminal text in Python",
    source = {
        url = "https://codeload.github.com/tartley/colorama/tar.gz/refs/tags/0.4.6",
        strip = 1,
    },
    dependencies = {  },
    python = {
        mode = "pip",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

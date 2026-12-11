-- py-rich 13.9.4 -- Python package port managed by gcpkg.
local recipe = require("gcpkg.recipe")

return recipe.python {
    name = "py-rich--textualize",
    version = "13.9.4",
    license = "MIT",
    homepage = "https://rich.readthedocs.io",
    description = "Rich text, tables, progress bars, and syntax highlighting in the terminal",
    source = {
        url = "https://codeload.github.com/Textualize/rich/tar.gz/refs/tags/v13.9.4",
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

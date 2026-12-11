-- py-idna 3.10 -- Python package port managed by gcpkg.
local recipe = require("gcpkg.recipe")

return recipe.python {
    name = "py-idna--kjd",
    version = "3.10",
    license = "BSD-3-Clause",
    homepage = "https://github.com/kjd/idna",
    description = "Internationalized Domain Names in Applications (IDNA) for Python",
    source = {
        url = "https://codeload.github.com/kjd/idna/tar.gz/refs/tags/v3.10",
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

-- py-isort 6.0.1 -- Python package port managed by gcpkg.
local recipe = require("gcpkg.recipe")

return recipe.python {
    name = "py-isort--pycqa",
    version = "6.0.1",
    license = "MIT",
    homepage = "https://pycqa.github.io/isort/",
    description = "Python utility/library to sort imports alphabetically",
    source = {
        url = "https://codeload.github.com/PyCQA/isort/tar.gz/refs/tags/6.0.1",
        strip = 1,
    },
    dependencies = {  },
    python = {
        mode = "pip",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

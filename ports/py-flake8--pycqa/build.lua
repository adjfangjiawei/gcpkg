-- py-flake8 7.1.2 -- Python package port managed by gcpkg.
local recipe = require("gcpkg.recipe")

return recipe.python {
    name = "py-flake8--pycqa",
    version = "7.1.2",
    license = "MIT",
    homepage = "https://flake8.pycqa.org",
    description = "Modular Python source code linter",
    source = {
        url = "https://codeload.github.com/PyCQA/flake8/tar.gz/refs/tags/7.1.2",
        strip = 1,
    },
    dependencies = {  },
    python = {
        mode = "pip",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

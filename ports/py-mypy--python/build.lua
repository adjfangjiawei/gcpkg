-- py-mypy 1.15.0 -- Python package port managed by gcpkg.
local recipe = require("gcpkg.recipe")

return recipe.python {
    name = "py-mypy--python",
    version = "1.15.0",
    license = "MIT",
    homepage = "https://mypy-lang.org",
    description = "Optional static type checker for Python",
    source = {
        url = "https://codeload.github.com/python/mypy/tar.gz/refs/tags/v1.15.0",
        strip = 1,
    },
    dependencies = {  },
    python = {
        mode = "pip",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

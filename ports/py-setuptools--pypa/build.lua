-- py-setuptools 76.0.0 -- Python package port managed by gcpkg.
local recipe = require("gcpkg.recipe")

return recipe.python {
    name = "py-setuptools--pypa",
    version = "76.0.0",
    license = "MIT",
    homepage = "https://setuptools.pypa.io",
    description = "Build, distribute, and install Python packages",
    source = {
        url = "https://codeload.github.com/pypa/setuptools/tar.gz/refs/tags/v76.0.0",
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

-- py-attrs 25.1.0 -- Python package port managed by gcpkg.
local recipe = require("gcpkg.recipe")

return recipe.python {
    name = "py-attrs--python-attrs",
    version = "25.1.0",
    license = "MIT",
    homepage = "https://www.attrs.org",
    description = "Classes without boilerplate for Python",
    source = {
        url = "https://codeload.github.com/python-attrs/attrs/tar.gz/refs/tags/25.1.0",
        strip = 1,
    },
    dependencies = {  },
    python = {
        mode = "pip",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

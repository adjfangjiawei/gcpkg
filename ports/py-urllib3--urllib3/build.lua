-- py-urllib3 2.3.0 -- Python package port managed by gcpkg.
local recipe = require("gcpkg.recipe")

return recipe.python {
    name = "py-urllib3--urllib3",
    version = "2.3.0",
    license = "MIT",
    homepage = "https://urllib3.readthedocs.io",
    description = "HTTP library with thread-safe connection pooling for Python",
    source = {
        url = "https://codeload.github.com/urllib3/urllib3/tar.gz/refs/tags/2.3.0",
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

-- py-dotenv 1.0.1 -- Python package port managed by gcpkg.
local recipe = require("gcpkg.recipe")

return recipe.python {
    name = "py-dotenv--theskumar",
    version = "1.0.1",
    license = "BSD-3-Clause",
    homepage = "https://github.com/theskumar/python-dotenv",
    description = "Reads key-value pairs from a .env file in Python",
    source = {
        url = "https://codeload.github.com/theskumar/python-dotenv/tar.gz/refs/tags/v1.0.1",
        strip = 1,
    },
    dependencies = {  },
    python = {
        mode = "pip",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

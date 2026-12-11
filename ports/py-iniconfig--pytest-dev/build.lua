-- py-iniconfig 2.1.0 -- Python package port managed by gcpkg.
local recipe = require("gcpkg.recipe")

return recipe.python {
    name = "py-iniconfig--pytest-dev",
    version = "2.1.0",
    license = "MIT",
    homepage = "https://github.com/pytest-dev/iniconfig",
    description = "Brain-dead simple config-ini parsing for Python",
    source = {
        url = "https://codeload.github.com/pytest-dev/iniconfig/tar.gz/refs/tags/v2.1.0",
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

-- py-tomli 2.2.1 -- Python package port managed by gcpkg.
local recipe = require("gcpkg.recipe")

return recipe.python {
    name = "py-tomli--hukkin",
    version = "2.2.1",
    license = "MIT",
    homepage = "https://github.com/hukkin/tomli",
    description = "Lil' TOML parser for Python",
    source = {
        url = "https://codeload.github.com/hukkin/tomli/tar.gz/refs/tags/2.2.1",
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

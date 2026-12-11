-- py-pyyaml 6.0.2 -- Python package port managed by gcpkg.
local recipe = require("gcpkg.recipe")

return recipe.python {
    name = "py-pyyaml--yaml",
    version = "6.0.2",
    license = "MIT",
    homepage = "https://pyyaml.org",
    description = "Full-featured YAML parser and emitter for Python",
    source = {
        url = "https://codeload.github.com/yaml/pyyaml/tar.gz/refs/tags/6.0.2",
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

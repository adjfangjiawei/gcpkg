-- py-sniffio 1.3.1 -- Python package port managed by gcpkg.
local recipe = require("gcpkg.recipe")

return recipe.python {
    name = "py-sniffio--python-trio",
    version = "1.3.1",
    license = "MIT OR Apache-2.0",
    homepage = "https://github.com/python-trio/sniffio",
    description = "Sniff out which async library your Python code is running under",
    source = {
        url = "https://codeload.github.com/python-trio/sniffio/tar.gz/refs/tags/v1.3.1",
        strip = 1,
    },
    dependencies = {  },
    python = {
        mode = "pip",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

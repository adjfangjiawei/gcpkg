-- py-h11 0.14.0 -- Python package port managed by gcpkg.
local recipe = require("gcpkg.recipe")

return recipe.python {
    name = "py-h11--python-hyper",
    version = "0.14.0",
    license = "MIT",
    homepage = "https://github.com/python-hyper/h11",
    description = "Pure-Python, bring-your-own-I/O implementation of HTTP/1.1",
    source = {
        url = "https://codeload.github.com/python-hyper/h11/tar.gz/refs/tags/v0.14.0",
        strip = 1,
    },
    dependencies = {  },
    python = {
        mode = "pip",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

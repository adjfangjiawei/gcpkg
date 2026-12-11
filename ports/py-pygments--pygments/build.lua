-- py-pygments 2.19.1 -- Python package port managed by gcpkg.
local recipe = require("gcpkg.recipe")

return recipe.python {
    name = "py-pygments--pygments",
    version = "2.19.1",
    license = "BSD-2-Clause",
    homepage = "https://pygments.org",
    description = "Generic syntax highlighter for Python",
    source = {
        url = "https://codeload.github.com/pygments/pygments/tar.gz/refs/tags/2.19.1",
        strip = 1,
    },
    dependencies = {  },
    python = {
        mode = "pip",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

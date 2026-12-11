-- py-tqdm 4.67.1 -- Python package port managed by gcpkg.
local recipe = require("gcpkg.recipe")

return recipe.python {
    name = "py-tqdm--tqdm",
    version = "4.67.1",
    license = "MPL-2.0 OR MIT",
    homepage = "https://tqdm.github.io",
    description = "Fast, extensible progress bar for Python and CLI",
    source = {
        url = "https://codeload.github.com/tqdm/tqdm/tar.gz/refs/tags/v4.67.1",
        strip = 1,
    },
    dependencies = {  },
    python = {
        mode = "pip",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

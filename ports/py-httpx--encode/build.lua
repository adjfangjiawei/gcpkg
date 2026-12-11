-- py-httpx 0.28.1 -- Python package port managed by gcpkg.
local recipe = require("gcpkg.recipe")

return recipe.python {
    name = "py-httpx--encode",
    version = "0.28.1",
    license = "BSD-3-Clause",
    homepage = "https://www.python-httpx.org",
    description = "Next-generation sync/async HTTP client for Python",
    source = {
        url = "https://codeload.github.com/encode/httpx/tar.gz/refs/tags/0.28.1",
        strip = 1,
    },
    dependencies = { "py-certifi--certifi", "py-idna--kjd" },
    python = {
        mode = "pip",
        args = {},
    },
    exports = {
        binaries = { "@PREFIX@/bin" },
    },
}

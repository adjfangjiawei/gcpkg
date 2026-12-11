-- py-httpcore 1.0.7 -- Python package port managed by gcpkg.
local recipe = require("gcpkg.recipe")

return recipe.python {
    name = "py-httpcore--encode",
    version = "1.0.7",
    license = "BSD-3-Clause",
    homepage = "https://www.encode.io/httpcore/",
    description = "Minimal low-level HTTP client for Python",
    source = {
        url = "https://codeload.github.com/encode/httpcore/tar.gz/refs/tags/1.0.7",
        strip = 1,
    },
    dependencies = { "py-certifi--certifi", "py-h11--python-hyper" },
    python = {
        mode = "pip",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

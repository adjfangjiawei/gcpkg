-- py-starlette 0.46.0 -- Python package port managed by gcpkg.
local recipe = require("gcpkg.recipe")

return recipe.python {
    name = "py-starlette--encode",
    version = "0.46.0",
    license = "BSD-3-Clause",
    homepage = "https://www.starlette.io",
    description = "Little ASGI framework that shines for Python async web apps",
    source = {
        url = "https://codeload.github.com/encode/starlette/tar.gz/refs/tags/0.46.0",
        strip = 1,
    },
    dependencies = { "py-anyio--agronholm" },
    python = {
        mode = "pip",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

-- py-uvicorn 0.34.0 -- Python package port managed by gcpkg.
local recipe = require("gcpkg.recipe")

return recipe.python {
    name = "py-uvicorn--encode",
    version = "0.34.0",
    license = "BSD-3-Clause",
    homepage = "https://www.uvicorn.org",
    description = "Lightning-fast ASGI server implementation for Python",
    source = {
        url = "https://codeload.github.com/encode/uvicorn/tar.gz/refs/tags/0.34.0",
        strip = 1,
    },
    dependencies = { "py-click--pallets", "py-h11--python-hyper" },
    python = {
        mode = "pip",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

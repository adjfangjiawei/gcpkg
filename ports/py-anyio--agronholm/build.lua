-- py-anyio 4.8.0 -- Python package port managed by gcpkg.
local recipe = require("gcpkg.recipe")

return recipe.python {
    name = "py-anyio--agronholm",
    version = "4.8.0",
    license = "MIT",
    homepage = "https://anyio.readthedocs.io",
    description = "High-level asynchronous concurrency and networking framework for Python",
    source = {
        url = "https://codeload.github.com/agronholm/anyio/tar.gz/refs/tags/4.8.0",
        strip = 1,
    },
    dependencies = { "py-idna--kjd", "py-sniffio--python-trio" },
    python = {
        mode = "pip",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

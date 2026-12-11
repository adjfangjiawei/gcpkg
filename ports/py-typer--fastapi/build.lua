-- py-typer 0.15.2 -- Python package port managed by gcpkg.
local recipe = require("gcpkg.recipe")

return recipe.python {
    name = "py-typer--fastapi",
    version = "0.15.2",
    license = "MIT",
    homepage = "https://typer.tiangolo.com",
    description = "Build great CLIs based on Python type hints",
    source = {
        url = "https://codeload.github.com/fastapi/typer/tar.gz/refs/tags/0.15.2",
        strip = 1,
    },
    dependencies = { "py-click--pallets" },
    python = {
        mode = "pip",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

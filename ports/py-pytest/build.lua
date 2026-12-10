-- py-pytest 8.3.5 -- Python package port managed by gcpkg.
local recipe = require("gcpkg.recipe")

return recipe.python {
    name = "py-pytest",
    version = "8.3.5",
    license = "MIT",
    homepage = "https://docs.pytest.org",
    description = "Full-featured Python testing framework",
    source = {
        url = "https://codeload.github.com/pytest-dev/pytest/tar.gz/refs/tags/8.3.5",
        strip = 1,
    },
    dependencies = { "py-pluggy", "py-iniconfig", "py-packaging" },
    python = {
        mode = "pip",
        args = {},
    },
    exports = {
        binaries = { "@PREFIX@/bin" },
    },
}

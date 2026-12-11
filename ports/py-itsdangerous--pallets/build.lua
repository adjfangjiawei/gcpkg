-- py-itsdangerous 2.2.0 -- Python package port managed by gcpkg.
local recipe = require("gcpkg.recipe")

return recipe.python {
    name = "py-itsdangerous--pallets",
    version = "2.2.0",
    license = "BSD-3-Clause",
    homepage = "https://palletsprojects.com/p/itsdangerous/",
    description = "Safely pass trusted data to untrusted environments in Python",
    source = {
        url = "https://codeload.github.com/pallets/itsdangerous/tar.gz/refs/tags/2.2.0",
        strip = 1,
    },
    dependencies = {  },
    python = {
        mode = "pip",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

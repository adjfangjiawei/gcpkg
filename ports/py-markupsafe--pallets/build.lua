-- py-markupsafe 3.0.2 -- Python package port managed by gcpkg.
local recipe = require("gcpkg.recipe")

return recipe.python {
    name = "py-markupsafe--pallets",
    version = "3.0.2",
    license = "BSD-3-Clause",
    homepage = "https://palletsprojects.com/p/markupsafe/",
    description = "Safely add untrusted strings to HTML/XML markup in Python",
    source = {
        url = "https://codeload.github.com/pallets/markupsafe/tar.gz/refs/tags/3.0.2",
        strip = 1,
    },
    dependencies = {  },
    python = {
        mode = "pip",
        args = {},
    },
    exports = {
        binaries = { "@PREFIX@/bin" },
    },
}

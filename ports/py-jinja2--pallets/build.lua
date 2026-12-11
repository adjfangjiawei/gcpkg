-- py-jinja2 3.1.6 -- Python package port managed by gcpkg.
local recipe = require("gcpkg.recipe")

return recipe.python {
    name = "py-jinja2--pallets",
    version = "3.1.6",
    license = "BSD-3-Clause",
    homepage = "https://palletsprojects.com/p/jinja/",
    description = "Modern and designer-friendly templating engine for Python",
    source = {
        url = "https://codeload.github.com/pallets/jinja/tar.gz/refs/tags/3.1.6",
        strip = 1,
    },
    dependencies = { "py-markupsafe--pallets" },
    python = {
        mode = "pip",
        args = {},
    },
    exports = {
        binaries = { "@PREFIX@/bin" },
    },
}

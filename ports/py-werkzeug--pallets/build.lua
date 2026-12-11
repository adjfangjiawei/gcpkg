-- py-werkzeug 3.1.3 -- Python package port managed by gcpkg.
local recipe = require("gcpkg.recipe")

return recipe.python {
    name = "py-werkzeug--pallets",
    version = "3.1.3",
    license = "BSD-3-Clause",
    homepage = "https://palletsprojects.com/p/werkzeug/",
    description = "Comprehensive WSGI web application library for Python",
    source = {
        url = "https://codeload.github.com/pallets/werkzeug/tar.gz/refs/tags/3.1.3",
        strip = 1,
    },
    dependencies = { "py-markupsafe--pallets" },
    python = {
        mode = "pip",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

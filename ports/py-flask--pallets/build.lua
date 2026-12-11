-- py-flask 3.1.0 -- Python package port managed by gcpkg.
local recipe = require("gcpkg.recipe")

return recipe.python {
    name = "py-flask--pallets",
    version = "3.1.0",
    license = "BSD-3-Clause",
    homepage = "https://flask.palletsprojects.com",
    description = "Lightweight WSGI web application framework for Python",
    source = {
        url = "https://codeload.github.com/pallets/flask/tar.gz/refs/tags/3.1.0",
        strip = 1,
    },
    dependencies = { "py-werkzeug--pallets", "py-jinja2--pallets", "py-itsdangerous--pallets", "py-click--pallets", "py-blinker--pallets-eco" },
    python = {
        mode = "pip",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

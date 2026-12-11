-- py-requests 2.32.3 -- Python package port managed by gcpkg.
local recipe = require("gcpkg.recipe")

return recipe.python {
    name = "py-requests--psf",
    version = "2.32.3",
    license = "Apache-2.0",
    homepage = "https://requests.readthedocs.io",
    description = "Elegant and simple HTTP library for Python",
    source = {
        url = "https://codeload.github.com/psf/requests/tar.gz/refs/tags/v2.32.3",
        strip = 1,
    },
    dependencies = { "py-urllib3--urllib3", "py-certifi--certifi", "py-idna--kjd", "py-charset-normalizer--jawah" },
    python = {
        mode = "pip",
        args = {},
    },
    exports = {
        binaries = { "@PREFIX@/bin" },
    },
}

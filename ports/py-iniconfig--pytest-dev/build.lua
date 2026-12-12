-- py-iniconfig 2.1.0 -- Python package port managed by gcpkg.
local recipe = require("gcpkg.recipe")

return recipe.python {
    python = {
        mode = "pip",
        args = {},
    },
    exports = {
        binaries = { "@PREFIX@/bin" },
    },
}

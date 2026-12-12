-- Pure build procedure for py-pytest--pytest-dev (all static metadata lives in features.yaml).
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

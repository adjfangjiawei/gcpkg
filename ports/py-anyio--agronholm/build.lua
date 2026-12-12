-- Pure build procedure for py-anyio--agronholm (all static metadata lives in features.yaml).
local recipe = require("gcpkg.recipe")

return recipe.python {
    python = {
        mode = "pip",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

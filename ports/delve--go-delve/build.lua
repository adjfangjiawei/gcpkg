-- delve 1.24.0 -- Go tool port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    go = {
        packages = { "./cmd/dlv" },
        output = "dlv",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

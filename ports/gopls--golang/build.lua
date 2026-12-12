-- gopls 0.18.1 -- Go tool port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    go = {
        source = "gopls",
        packages = { "." },
        output = "gopls",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

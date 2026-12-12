-- act 0.2.74 -- Go tool port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    go = {
        packages = { "." },
        output = "act",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

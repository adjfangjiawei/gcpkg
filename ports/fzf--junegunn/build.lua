-- fzf 0.60.3 -- Go tool port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    go = {
        packages = { "." },
        output = "fzf",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

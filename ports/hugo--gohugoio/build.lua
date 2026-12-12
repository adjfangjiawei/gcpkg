-- hugo 0.145.0 -- Go tool port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    go = {
        packages = { "." },
        output = "hugo",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

-- gh 2.67.0 -- Go tool port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    go = {
        packages = { "./cmd/gh" },
        output = "gh",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

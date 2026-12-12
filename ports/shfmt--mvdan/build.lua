-- shfmt 3.11.0 -- Go tool port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    go = {
        packages = { "./cmd/shfmt" },
        output = "shfmt",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

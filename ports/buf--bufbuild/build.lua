-- buf 1.50.1 -- Go tool port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    go = {
        packages = { "./cmd/buf" },
        output = "buf",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

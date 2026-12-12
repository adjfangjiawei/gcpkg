-- sops 3.9.4 -- Go tool port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    go = {
        packages = { "./cmd/sops" },
        output = "sops",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

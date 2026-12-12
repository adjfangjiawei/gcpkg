-- k8s/kind 0.33.0 -- Go CLI port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    go = {
        packages = { "." },
        output = "kind",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

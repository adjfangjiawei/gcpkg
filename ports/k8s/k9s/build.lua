-- k8s/k9s 0.60.0 -- Go CLI port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    go = {
        packages = { "." },
        output = "k9s",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

-- k8s/kubectl 1.37.4 -- Go CLI port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    go = {
        packages = { "./cmd/kubectl" },
        output = "kubectl",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

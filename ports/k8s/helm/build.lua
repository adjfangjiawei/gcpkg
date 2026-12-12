-- k8s/helm 4.3.3 -- Go CLI port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    go = {
        packages = { "./cmd/helm" },
        output = "helm",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

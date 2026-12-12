-- k8s/minikube 1.39.0 -- Go CLI port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    go = {
        packages = { "./cmd/minikube" },
        output = "minikube",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

-- k8s/kubeadm 1.37.4 -- Go CLI port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    go = {
        packages = { "./cmd/kubeadm" },
        output = "kubeadm",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

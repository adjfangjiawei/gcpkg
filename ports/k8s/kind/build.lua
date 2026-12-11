-- k8s/kind 0.33.0 -- Go CLI port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    name = "k8s/kind",
    version = "0.33.0",
    license = "Apache-2.0",
    homepage = "https://kind.sigs.k8s.io",
    description = "kind (Kubernetes IN Docker) local cluster tool",
    abi_surface = "tool",
    source = {
        url = "https://codeload.github.com/kubernetes-sigs/kind/tar.gz/refs/tags/v0.33.0",
        strip = 1,
    },
    dependencies = { "golang" },
    go = {
        packages = { "." },
        output = "kind",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

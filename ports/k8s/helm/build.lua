-- k8s/helm 4.3.3 -- Go CLI port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    name = "k8s/helm",
    version = "4.3.3",
    license = "Apache-2.0",
    homepage = "https://helm.sh",
    description = "Helm Kubernetes package manager CLI",
    abi_surface = "tool",
    source = {
        url = "https://codeload.github.com/helm/helm/tar.gz/refs/tags/v4.3.3",
        strip = 1,
    },
    dependencies = { "golang" },
    go = {
        packages = { "./cmd/helm" },
        output = "helm",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

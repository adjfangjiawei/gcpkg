-- k8s/minikube 1.39.0 -- Go CLI port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    name = "k8s/minikube",
    version = "1.39.0",
    license = "Apache-2.0",
    homepage = "https://minikube.sigs.k8s.io",
    description = "minikube local single-node Kubernetes cluster CLI",
    abi_surface = "tool",
    source = {
        url = "https://codeload.github.com/kubernetes/minikube/tar.gz/refs/tags/v1.39.0",
        strip = 1,
    },
    dependencies = { "golang" },
    go = {
        packages = { "./cmd/minikube" },
        output = "minikube",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

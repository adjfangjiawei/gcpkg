-- k8s/kubeadm 1.37.4 -- Go CLI port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    name = "k8s/kubeadm",
    version = "1.37.4",
    license = "Apache-2.0",
    homepage = "https://kubernetes.io/docs/reference/setup-tools/kubeadm/",
    description = "Kubernetes cluster bootstrap CLI (kubeadm)",
    abi_surface = "tool",
    source = {
        url = "https://codeload.github.com/kubernetes/kubernetes/tar.gz/refs/tags/v1.37.4",
        strip = 1,
    },
    dependencies = { "golang" },
    go = {
        packages = { "./cmd/kubeadm" },
        output = "kubeadm",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

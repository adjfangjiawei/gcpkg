-- k8s 1.37.4 -- umbrella meta-port.
local recipe = require("gcpkg.recipe")

return recipe.meta {
    name = "k8s",
    version = "1.37.4",
    license = "Apache-2.0",
    homepage = "https://kubernetes.io",
    description = "Kubernetes (k8s) CLI & cluster tooling umbrella (kubectl, kubeadm, helm, k9s, kind, minikube)",
    dependencies = { "k8s/kubectl", "k8s/helm", "k8s/k9s", "k8s/kind", "k8s/minikube", "k8s/kubeadm" },
}

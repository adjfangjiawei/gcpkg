-- k8s/k9s 0.60.0 -- Go CLI port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    name = "k8s/k9s",
    version = "0.60.0",
    license = "Apache-2.0",
    homepage = "https://k9scli.io",
    description = "K9s terminal UI to interact with Kubernetes clusters",
    abi_surface = "tool",
    source = {
        url = "https://codeload.github.com/derailed/k9s/tar.gz/refs/tags/v0.60.0",
        strip = 1,
    },
    dependencies = { "golang" },
    go = {
        packages = { "." },
        output = "k9s",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

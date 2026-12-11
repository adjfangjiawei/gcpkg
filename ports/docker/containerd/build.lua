-- docker/containerd 2.4.3 -- Go CLI port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    name = "docker/containerd",
    version = "2.4.3",
    license = "Apache-2.0",
    homepage = "https://containerd.io",
    description = "containerd industry-standard OCI container runtime daemon",
    abi_surface = "tool",
    source = {
        url = "https://codeload.github.com/containerd/containerd/tar.gz/refs/tags/v2.4.3",
        strip = 1,
    },
    dependencies = { "golang" },
    go = {
        packages = { "./cmd/containerd", "./cmd/ctr" },
        output = "containerd",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

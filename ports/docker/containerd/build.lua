-- docker/containerd 2.4.3 -- Go CLI port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    go = {
        packages = { "./cmd/containerd", "./cmd/ctr" },
        output = "containerd",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

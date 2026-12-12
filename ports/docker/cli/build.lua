-- docker/cli 29.10.2 -- Go CLI port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    go = {
        packages = { "./cmd/docker" },
        output = "docker",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

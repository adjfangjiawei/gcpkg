-- docker/buildx 0.39.1 -- Go CLI port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    go = {
        packages = { "./cmd/buildx" },
        output = "docker-buildx",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

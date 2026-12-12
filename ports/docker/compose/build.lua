-- docker/compose 5.8.1 -- Go CLI port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    go = {
        packages = { "./cmd" },
        output = "docker-compose",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

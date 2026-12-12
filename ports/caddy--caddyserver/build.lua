-- caddy 2.9.1 -- Go tool port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    go = {
        packages = { "./cmd/caddy" },
        output = "caddy",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

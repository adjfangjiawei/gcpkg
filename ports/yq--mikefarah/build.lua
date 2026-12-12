-- yq 4.45.1 -- Go tool port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    go = {
        packages = { "." },
        output = "yq",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

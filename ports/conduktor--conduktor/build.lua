-- conduktor--conduktor 0.10.0 -- Go CLI port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    go = {
        packages = { "." },
        output = "conduktor",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

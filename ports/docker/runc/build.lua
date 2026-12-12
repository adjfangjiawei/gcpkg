-- docker/runc 1.6.0 -- Go CLI port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    go = {
        packages = { "." },
        output = "runc",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

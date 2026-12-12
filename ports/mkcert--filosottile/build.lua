-- mkcert 1.4.4 -- Go tool port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    go = {
        packages = { "." },
        output = "mkcert",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

-- restic 0.17.3 -- Go tool port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    go = {
        packages = { "./cmd/restic" },
        output = "restic",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

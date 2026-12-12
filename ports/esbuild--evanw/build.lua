-- esbuild 0.25.1 -- Go tool port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    go = {
        packages = { "./cmd/esbuild" },
        output = "esbuild",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

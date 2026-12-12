-- grpcurl 1.9.3 -- Go tool port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    go = {
        packages = { "./cmd/grpcurl" },
        output = "grpcurl",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

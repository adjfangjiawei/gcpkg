-- delve 1.24.0 -- Go tool port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    name = "delve--go-delve",
    version = "1.24.0",
    license = "MIT",
    homepage = "https://github.com/go-delve/delve",
    description = "Debugger for the Go programming language (dlv)",
    source = {
        url = "https://codeload.github.com/go-delve/delve/tar.gz/refs/tags/v1.24.0",
        strip = 1,
    },
    dependencies = { "golang" },
    go = {
        packages = { "./cmd/dlv" },
        output = "dlv",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

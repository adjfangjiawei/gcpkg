-- gopls 0.18.1 -- Go tool port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    name = "gopls--golang",
    version = "0.18.1",
    license = "BSD-3-Clause",
    homepage = "https://pkg.go.dev/golang.org/x/tools/gopls",
    description = "Official Go language server (LSP)",
    source = {
        url = "https://codeload.github.com/golang/tools/tar.gz/refs/tags/gopls/v0.18.1",
        strip = 1,
    },
    dependencies = { "golang" },
    go = {
        source = "gopls",
        packages = { "." },
        output = "gopls",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

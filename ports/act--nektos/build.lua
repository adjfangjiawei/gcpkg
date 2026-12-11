-- act 0.2.74 -- Go tool port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    name = "act--nektos",
    version = "0.2.74",
    license = "MIT",
    homepage = "https://nektosact.com",
    description = "Run your GitHub Actions workflows locally",
    source = {
        url = "https://codeload.github.com/nektos/act/tar.gz/refs/tags/v0.2.74",
        strip = 1,
    },
    dependencies = { "golang" },
    go = {
        packages = { "." },
        output = "act",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

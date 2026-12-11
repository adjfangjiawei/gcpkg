-- lazygit 0.48.0 -- Go tool port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    name = "lazygit--jesseduffield",
    version = "0.48.0",
    license = "MIT",
    homepage = "https://github.com/jesseduffield/lazygit",
    description = "Simple terminal UI for git commands",
    source = {
        url = "https://codeload.github.com/jesseduffield/lazygit/tar.gz/refs/tags/v0.48.0",
        strip = 1,
    },
    dependencies = { "golang" },
    go = {
        packages = { "." },
        output = "lazygit",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

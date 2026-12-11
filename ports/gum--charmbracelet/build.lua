-- gum 0.15.2 -- Go tool port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    name = "gum--charmbracelet",
    version = "0.15.2",
    license = "MIT",
    homepage = "https://github.com/charmbracelet/gum",
    description = "Tool for glamorous shell scripts",
    source = {
        url = "https://codeload.github.com/charmbracelet/gum/tar.gz/refs/tags/v0.15.2",
        strip = 1,
    },
    dependencies = { "golang" },
    go = {
        packages = { "." },
        output = "gum",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

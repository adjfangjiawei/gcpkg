-- glow 2.1.0 -- Go tool port built with gcpkg's self-contained golang toolchain.
local recipe = require("gcpkg.recipe")

return recipe.go {
    name = "glow--charmbracelet",
    version = "2.1.0",
    license = "MIT",
    homepage = "https://github.com/charmbracelet/glow",
    description = "Render markdown on the CLI with pizzazz",
    source = {
        url = "https://codeload.github.com/charmbracelet/glow/tar.gz/refs/tags/v2.1.0",
        strip = 1,
    },
    dependencies = { "golang" },
    go = {
        packages = { "." },
        output = "glow",
        args = {},
    },
    exports = { binaries = { "@PREFIX@/bin" } },
}

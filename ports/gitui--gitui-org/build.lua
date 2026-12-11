-- gitui 0.27.0 -- Rust tool port built with gcpkg's rust-toolchain.
local recipe = require("gcpkg.recipe")

return recipe.cargo {
    name = "gitui--gitui-org",
    version = "0.27.0",
    license = "MIT",
    homepage = "https://github.com/gitui-org/gitui",
    description = "Blazing fast terminal-UI for Git written in Rust",
    source = {
        url = "https://codeload.github.com/gitui-org/gitui/tar.gz/refs/tags/v0.27.0",
        strip = 1,
    },
    dependencies = { "rust--rust-lang[standalone]" },
    cargo = { args = {} },
    exports = { binaries = { "@PREFIX@/bin" } },
}

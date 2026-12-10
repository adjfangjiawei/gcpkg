-- watchexec 2.2.1 -- Rust tool port built with gcpkg's rust-toolchain.
local recipe = require("gcpkg.recipe")

return recipe.cargo {
    name = "watchexec",
    version = "2.2.1",
    license = "Apache-2.0",
    homepage = "https://watchexec.github.io",
    description = "Executes commands in response to file modifications",
    source = {
        url = "https://codeload.github.com/watchexec/watchexec/tar.gz/refs/tags/v2.2.1",
        strip = 1,
    },
    dependencies = { "rust[standalone]" },
    cargo = { args = {} },
    exports = { binaries = { "@PREFIX@/bin" } },
}

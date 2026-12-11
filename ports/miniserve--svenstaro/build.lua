-- miniserve 0.28.0 -- Rust tool port built with gcpkg's rust-toolchain.
local recipe = require("gcpkg.recipe")

return recipe.cargo {
    name = "miniserve--svenstaro",
    version = "0.28.0",
    license = "MIT",
    homepage = "https://github.com/svenstaro/miniserve",
    description = "CLI tool to quickly serve files and directories over HTTP",
    source = {
        url = "https://codeload.github.com/svenstaro/miniserve/tar.gz/refs/tags/v0.28.0",
        strip = 1,
    },
    dependencies = { "rust--rust-lang[standalone]" },
    cargo = { args = {} },
    exports = { binaries = { "@PREFIX@/bin" } },
}

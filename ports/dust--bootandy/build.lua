-- dust 1.1.1 -- Rust tool port built with gcpkg's rust-toolchain.
local recipe = require("gcpkg.recipe")

return recipe.cargo {
    name = "dust--bootandy",
    version = "1.1.1",
    license = "Apache-2.0",
    homepage = "https://github.com/bootandy/dust",
    description = "More intuitive version of du written in Rust",
    source = {
        url = "https://codeload.github.com/bootandy/dust/tar.gz/refs/tags/v1.1.1",
        strip = 1,
    },
    dependencies = { "rust--rust-lang[standalone]" },
    cargo = { args = {} },
    exports = { binaries = { "@PREFIX@/bin" } },
}

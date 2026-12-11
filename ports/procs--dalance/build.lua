-- procs 0.14.9 -- Rust tool port built with gcpkg's rust-toolchain.
local recipe = require("gcpkg.recipe")

return recipe.cargo {
    name = "procs--dalance",
    version = "0.14.9",
    license = "MIT",
    homepage = "https://github.com/dalance/procs",
    description = "Modern replacement for ps written in Rust",
    source = {
        url = "https://codeload.github.com/dalance/procs/tar.gz/refs/tags/v0.14.9",
        strip = 1,
    },
    dependencies = { "rust--rust-lang[standalone]" },
    cargo = { args = {} },
    exports = { binaries = { "@PREFIX@/bin" } },
}

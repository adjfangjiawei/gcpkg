-- bat 0.25.0 -- Rust tool/crate port built with gcpkg's rust-toolchain.
local recipe = require("gcpkg.recipe")

return recipe.cargo {
    name = "bat--sharkdp",
    version = "0.25.0",
    license = "Apache-2.0 OR MIT",
    homepage = "https://github.com/sharkdp/bat",
    description = "Cat clone with syntax highlighting and Git integration",
    source = {
        url = "https://codeload.github.com/sharkdp/bat/tar.gz/refs/tags/v0.25.0",
        strip = 1,
    },
    dependencies = { "rust--rust-lang[standalone]" },
    cargo = { args = {} },
    exports = {
        libdirs = { "@LIBDIR@" },
        binaries = { "@PREFIX@/bin" },
    },
}

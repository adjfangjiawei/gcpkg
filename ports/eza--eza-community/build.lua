-- eza 0.20.23 -- Rust tool/crate port built with gcpkg's rust-toolchain.
local recipe = require("gcpkg.recipe")

return recipe.cargo {
    name = "eza--eza-community",
    version = "0.20.23",
    license = "MIT",
    homepage = "https://eza.rocks",
    description = "Modern, maintained replacement for ls",
    source = {
        url = "https://codeload.github.com/eza-community/eza/tar.gz/refs/tags/v0.20.23",
        strip = 1,
    },
    dependencies = { "rust--rust-lang[standalone]" },
    cargo = { args = {} },
    exports = {
        libdirs = { "@LIBDIR@" },
        binaries = { "@PREFIX@/bin" },
    },
}

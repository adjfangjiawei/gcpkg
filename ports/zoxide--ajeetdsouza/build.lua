-- zoxide 0.9.7 -- Rust tool/crate port built with gcpkg's rust-toolchain.
local recipe = require("gcpkg.recipe")

return recipe.cargo {
    name = "zoxide--ajeetdsouza",
    version = "0.9.7",
    license = "MIT",
    homepage = "https://github.com/ajeetdsouza/zoxide",
    description = "Smarter cd command inspired by z and autojump",
    source = {
        url = "https://codeload.github.com/ajeetdsouza/zoxide/tar.gz/refs/tags/v0.9.7",
        strip = 1,
    },
    dependencies = { "rust--rust-lang[standalone]" },
    cargo = { args = {} },
    exports = {
        libdirs = { "@LIBDIR@" },
        binaries = { "@PREFIX@/bin" },
    },
}

-- taplo 0.9.3 -- Rust tool/crate port built with gcpkg's rust-toolchain.
local recipe = require("gcpkg.recipe")

return recipe.cargo {
    name = "taplo--tamasfe",
    version = "0.9.3",
    license = "MIT",
    homepage = "https://taplo.tamasfe.dev",
    description = "TOML toolkit, formatter, linter, and language server",
    source = {
        url = "https://codeload.github.com/tamasfe/taplo/tar.gz/refs/tags/0.9.3",
        strip = 1,
    },
    dependencies = { "rust--rust-lang[standalone]" },
    cargo = { args = {} },
    exports = {
        libdirs = { "@LIBDIR@" },
        binaries = { "@PREFIX@/bin" },
    },
}

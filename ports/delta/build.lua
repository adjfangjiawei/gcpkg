-- delta 0.18.2 -- Rust tool/crate port built with gcpkg's rust-toolchain.
local recipe = require("gcpkg.recipe")

return recipe.cargo {
    name = "delta",
    version = "0.18.2",
    license = "MIT",
    homepage = "https://dandavison.github.io/delta/",
    description = "Syntax-highlighting pager for git, diff, and grep output",
    source = {
        url = "https://codeload.github.com/dandavison/delta/tar.gz/refs/tags/0.18.2",
        strip = 1,
    },
    dependencies = { "rust[standalone]" },
    cargo = { args = {} },
    exports = {
        libdirs = { "@LIBDIR@" },
        binaries = { "@PREFIX@/bin" },
    },
}

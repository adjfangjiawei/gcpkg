-- just 1.39.0 -- Rust tool/crate port built with gcpkg's rust-toolchain.
local recipe = require("gcpkg.recipe")

return recipe.cargo {
    name = "just",
    version = "1.39.0",
    license = "CC0-1.0",
    homepage = "https://just.systems",
    description = "Handy command runner for saving and running project-specific commands",
    source = {
        url = "https://codeload.github.com/casey/just/tar.gz/refs/tags/1.39.0",
        strip = 1,
    },
    dependencies = { "rust[standalone]" },
    cargo = { args = {} },
    exports = {
        libdirs = { "@LIBDIR@" },
        binaries = { "@PREFIX@/bin" },
    },
}

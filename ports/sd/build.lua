-- sd 1.0.0 -- Rust tool/crate port built with gcpkg's rust-toolchain.
local recipe = require("gcpkg.recipe")

return recipe.cargo {
    name = "sd",
    version = "1.0.0",
    license = "MIT",
    homepage = "https://github.com/chmln/sd",
    description = "Intuitive find and replace CLI (modern sed alternative)",
    source = {
        url = "https://codeload.github.com/chmln/sd/tar.gz/refs/tags/v1.0.0",
        strip = 1,
    },
    dependencies = { "rust[standalone]" },
    cargo = { args = {} },
    exports = {
        libdirs = { "@LIBDIR@" },
        binaries = { "@PREFIX@/bin" },
    },
}

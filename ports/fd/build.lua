-- fd 10.2.0 -- Rust tool/crate port built with gcpkg's rust-toolchain.
local recipe = require("gcpkg.recipe")

return recipe.cargo {
    name = "fd",
    version = "10.2.0",
    license = "Apache-2.0 OR MIT",
    homepage = "https://github.com/sharkdp/fd",
    description = "Simple, fast, and user-friendly alternative to find",
    source = {
        url = "https://codeload.github.com/sharkdp/fd/tar.gz/refs/tags/v10.2.0",
        strip = 1,
    },
    dependencies = { "rust[standalone]" },
    cargo = { args = {} },
    exports = {
        libdirs = { "@LIBDIR@" },
        binaries = { "@PREFIX@/bin" },
    },
}

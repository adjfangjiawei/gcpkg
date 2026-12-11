-- hyperfine 1.19.0 -- Rust tool/crate port built with gcpkg's rust-toolchain.
local recipe = require("gcpkg.recipe")

return recipe.cargo {
    name = "hyperfine--sharkdp",
    version = "1.19.0",
    license = "Apache-2.0 OR MIT",
    homepage = "https://github.com/sharkdp/hyperfine",
    description = "Command-line benchmarking tool",
    source = {
        url = "https://codeload.github.com/sharkdp/hyperfine/tar.gz/refs/tags/v1.19.0",
        strip = 1,
    },
    dependencies = { "rust--rust-lang[standalone]" },
    cargo = { args = {} },
    exports = {
        libdirs = { "@LIBDIR@" },
        binaries = { "@PREFIX@/bin" },
    },
}

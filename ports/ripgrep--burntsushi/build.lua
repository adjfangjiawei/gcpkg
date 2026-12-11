-- ripgrep 14.1.1 -- Rust tool/crate port built with gcpkg's rust-toolchain.
local recipe = require("gcpkg.recipe")

return recipe.cargo {
    name = "ripgrep--burntsushi",
    version = "14.1.1",
    license = "MIT OR Unlicense",
    homepage = "https://github.com/BurntSushi/ripgrep",
    description = "Line-oriented recursive regex search tool (rg)",
    source = {
        url = "https://codeload.github.com/BurntSushi/ripgrep/tar.gz/refs/tags/14.1.1",
        strip = 1,
    },
    dependencies = { "rust--rust-lang[standalone]" },
    cargo = { args = {} },
    exports = {
        libdirs = { "@LIBDIR@" },
        binaries = { "@PREFIX@/bin" },
    },
}

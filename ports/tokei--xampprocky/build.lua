-- tokei 12.1.2 -- Rust tool/crate port built with gcpkg's rust-toolchain.
local recipe = require("gcpkg.recipe")

return recipe.cargo {
    name = "tokei--xampprocky",
    version = "12.1.2",
    license = "Apache-2.0 OR MIT",
    homepage = "https://github.com/XAMPPRocky/tokei",
    description = "Fast code statistics and line-counting tool",
    source = {
        url = "https://codeload.github.com/XAMPPRocky/tokei/tar.gz/refs/tags/v12.1.2",
        strip = 1,
    },
    dependencies = { "rust--rust-lang[standalone]" },
    cargo = { args = {} },
    exports = {
        libdirs = { "@LIBDIR@" },
        binaries = { "@PREFIX@/bin" },
    },
}

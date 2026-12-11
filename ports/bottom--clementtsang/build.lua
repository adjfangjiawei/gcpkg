-- bottom 0.10.2 -- Rust tool port built with gcpkg's rust-toolchain.
local recipe = require("gcpkg.recipe")

return recipe.cargo {
    name = "bottom--clementtsang",
    version = "0.10.2",
    license = "MIT",
    homepage = "https://clementtsang.github.io/bottom/",
    description = "Cross-platform graphical process/system monitor for the terminal",
    source = {
        url = "https://codeload.github.com/ClementTsang/bottom/tar.gz/refs/tags/0.10.2",
        strip = 1,
    },
    dependencies = { "rust--rust-lang[standalone]" },
    cargo = { args = {} },
    exports = { binaries = { "@PREFIX@/bin" } },
}

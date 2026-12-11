-- xh 0.24.0 -- Rust tool port built with gcpkg's rust-toolchain.
local recipe = require("gcpkg.recipe")

return recipe.cargo {
    name = "xh--ducaale",
    version = "0.24.0",
    license = "MIT",
    homepage = "https://github.com/ducaale/xh",
    description = "Friendly and fast tool for sending HTTP requests (HTTPie in Rust)",
    source = {
        url = "https://codeload.github.com/ducaale/xh/tar.gz/refs/tags/v0.24.0",
        strip = 1,
    },
    dependencies = { "rust--rust-lang[standalone]" },
    cargo = { args = {} },
    exports = { binaries = { "@PREFIX@/bin" } },
}

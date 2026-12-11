-- sccache 0.10.0 -- shared compilation cache for C/C++/Rust/CUDA.
local recipe = require("gcpkg.recipe")

return recipe.cargo {
    name = "sccache--mozilla",
    version = "0.10.0",
    license = "Apache-2.0",
    homepage = "https://github.com/mozilla/sccache",
    description = "Ccache-like compiler caching tool supporting C, C++, Rust, and cloud backends",
    source = {
        url = "https://codeload.github.com/mozilla/sccache/tar.gz/refs/tags/v0.10.0",
        strip = 1,
    },
    dependencies = { "rust--rust-lang[standalone]" },
    cargo = { args = {} },
    exports = { binaries = { "@PREFIX@/bin" } },
}

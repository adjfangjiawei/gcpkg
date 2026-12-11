-- cbindgen 0.28.0 -- Rust tool/crate port built with gcpkg's rust-toolchain.
local recipe = require("gcpkg.recipe")

return recipe.cargo {
    name = "cbindgen--mozilla",
    version = "0.28.0",
    license = "MPL-2.0",
    homepage = "https://github.com/mozilla/cbindgen",
    description = "Generate C/C++11 headers for Rust libraries exposing a public C API",
    source = {
        url = "https://codeload.github.com/mozilla/cbindgen/tar.gz/refs/tags/v0.28.0",
        strip = 1,
    },
    dependencies = { "rust--rust-lang[standalone]" },
    cargo = { args = {} },
    exports = {
        libdirs = { "@LIBDIR@" },
        binaries = { "@PREFIX@/bin" },
    },
}

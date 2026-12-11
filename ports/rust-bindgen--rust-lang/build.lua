-- rust-bindgen 0.71.1 -- Rust tool/crate port built with gcpkg's rust-toolchain.
local recipe = require("gcpkg.recipe")

return recipe.cargo {
    name = "rust-bindgen--rust-lang",
    version = "0.71.1",
    license = "BSD-3-Clause",
    homepage = "https://rust-lang.github.io/rust-bindgen/",
    description = "Automatically generates Rust FFI bindings to C and C++ libraries",
    source = {
        url = "https://codeload.github.com/rust-lang/rust-bindgen/tar.gz/refs/tags/v0.71.1",
        strip = 1,
    },
    dependencies = { "rust--rust-lang[standalone]" },
    cargo = { args = {} },
    exports = {
        libdirs = { "@LIBDIR@" },
        binaries = { "@PREFIX@/bin" },
    },
}

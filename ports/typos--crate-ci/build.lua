-- typos 1.30.0 -- Rust tool/crate port built with gcpkg's rust-toolchain.
local recipe = require("gcpkg.recipe")

return recipe.cargo {
    name = "typos--crate-ci",
    version = "1.30.0",
    license = "Apache-2.0 OR MIT",
    homepage = "https://github.com/crate-ci/typos",
    description = "Source code spell checker with low false positives",
    source = {
        url = "https://codeload.github.com/crate-ci/typos/tar.gz/refs/tags/v1.30.0",
        strip = 1,
    },
    dependencies = { "rust--rust-lang[standalone]" },
    cargo = { args = {} },
    exports = {
        libdirs = { "@LIBDIR@" },
        binaries = { "@PREFIX@/bin" },
    },
}

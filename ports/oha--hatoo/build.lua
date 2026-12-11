-- oha 1.7.0 -- Rust tool port built with gcpkg's rust-toolchain.
local recipe = require("gcpkg.recipe")

return recipe.cargo {
    name = "oha--hatoo",
    version = "1.7.0",
    license = "MIT",
    homepage = "https://github.com/hatoo/oha",
    description = "HTTP load generator with realtime TUI inspired by rakyll/hey",
    source = {
        url = "https://codeload.github.com/hatoo/oha/tar.gz/refs/tags/v1.7.0",
        strip = 1,
    },
    dependencies = { "rust--rust-lang[standalone]" },
    cargo = { args = {} },
    exports = { binaries = { "@PREFIX@/bin" } },
}

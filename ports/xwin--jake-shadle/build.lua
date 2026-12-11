-- xwin 0.10.0 -- Cross-compilation Microsoft CRT / MSVC & Windows SDK fetcher.
local recipe = require("gcpkg.recipe")

return recipe.cargo {
    name = "xwin--jake-shadle",
    version = "0.10.0",
    license = "MIT OR Apache-2.0",
    homepage = "https://github.com/Jake-Shadle/xwin",
    description = "Utility for downloading and packaging Microsoft CRT/MSVC & Windows SDK for cross-compilation",
    abi_surface = "tool",
    source = {
        url = "https://codeload.github.com/Jake-Shadle/xwin/tar.gz/refs/tags/0.10.0",
        strip = 1,
    },
    dependencies = { "rust--rust-lang[standalone]" },
    cargo = { args = {} },
    exports = { binaries = { "@PREFIX@/bin" } },
}

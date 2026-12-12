-- bottom 0.10.2 -- Rust tool port built with gcpkg's rust-toolchain.
local recipe = require("gcpkg.recipe")

return recipe.cargo {
    cargo = { args = {} },
    exports = { binaries = { "@PREFIX@/bin" } },
}

-- sccache 0.10.0 -- shared compilation cache for C/C++/Rust/CUDA.
local recipe = require("gcpkg.recipe")

return recipe.cargo {
    cargo = { args = {} },
    exports = { binaries = { "@PREFIX@/bin" } },
}

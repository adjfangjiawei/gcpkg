-- xwin 0.10.0 -- Cross-compilation Microsoft CRT / MSVC & Windows SDK fetcher.
local recipe = require("gcpkg.recipe")

return recipe.cargo {
    cargo = { args = {} },
    exports = { binaries = { "@PREFIX@/bin" } },
}

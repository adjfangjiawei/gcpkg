-- automake 1.17 -- self-contained GNU build tool port.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    autotools = { args = {} },
    exports = { binaries = { "@PREFIX@/bin" } },
}

-- patch 2.7.6 -- self-contained GNU build tool port.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    autotools = { args = {} },
    exports = { binaries = { "@PREFIX@/bin" } },
}

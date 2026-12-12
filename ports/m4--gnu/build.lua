-- m4 1.4.19 -- self-contained build/codegen tool port.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    autotools = { args = {} },
    exports = { binaries = { "@PREFIX@/bin" } },
}

-- gmake 4.4.1 -- self-contained build/codegen tool port.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    autotools = { args = {} },
    exports = { binaries = { "@PREFIX@/bin" } },
}

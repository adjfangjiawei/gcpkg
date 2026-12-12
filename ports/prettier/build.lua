-- prettier 3.5.3 -- Node.js tool port managed by gcpkg's self-contained nodejs toolchain.
local recipe = require("gcpkg.recipe")

return recipe.npm {
    npm = { args = {} },
    exports = {
        libdirs = { "@PREFIX@/lib/node_modules" },
        binaries = { "@PREFIX@/bin" },
    },
}

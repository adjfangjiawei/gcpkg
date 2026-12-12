-- XCB protocol descriptions + xcbgen Python module (data-only port)
-- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    autotools = {
        args = {},
    },
    exports = {
      includes = { "@PREFIX@/include" }
    },
}

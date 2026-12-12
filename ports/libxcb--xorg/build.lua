-- X C Binding (XCB) library
-- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.autotools {
    autotools = {
        args = {},
    },
    exports = {
      includes = { "@PREFIX@/include" },
      libdirs = { "@LIBDIR@" },
      libs = { "xcb" }
    },
}

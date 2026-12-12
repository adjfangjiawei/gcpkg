-- GNOME XML parser and toolkit
-- gcpkg port definition.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        defines = {},
    },
    exports = {
      includes = { "@PREFIX@/include/libxml2", "@PREFIX@/include" },
      libdirs = { "@LIBDIR@" },
      libs = { "xml2" }
    },
}

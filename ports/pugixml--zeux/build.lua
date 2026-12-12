-- pugixml 1.14 -- gcpkg port definition.
-- C++ XML DOM; static build.

local recipe = require("gcpkg.recipe")

return recipe.cmake {
    cmake = {
        defines = {},
        args = {},
    },
    exports = {
      includes = {
        "@PREFIX@/include",
      },
      libdirs = {
        "@LIBDIR@",
      },
      libs = {
        "pugixml",
      },
      binaries = {},
    },
}

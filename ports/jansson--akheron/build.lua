-- jansson 2.15.1 -- gcpkg port definition.
-- JSON C library; complements the existing json-c port.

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
        "jansson",
      },
      binaries = {},
    },
}
